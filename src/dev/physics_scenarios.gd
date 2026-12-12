extends Node
## Physics lane scenario (docs/PHYSICS.md): ONE batched, headless run that audits every prop's colliders and
## stress-tests prop physics in the connected apartment, logging numbers to compare before / after a change.
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 -Scenario propstress -Headless -Timeout 1800 `
##       -Engine "--fixed-fps 60" -Extra "--quality=2" -OutName propstress_after
##   --sections=audit+inventory+settle+stand+walk+books+weapons+push+stream+restore+cost   (default: all, in this order)
##   --maxbooks=N   pull at most N books per room (default: every book)
##
## Results: log lines "PS ..." and shots/<out>/propstress.json (tools/physics/prop_check.py reads the audit part).
## Every section runs as its own coroutine under a time limit: a script error in one does not stop the others.

const TOL := 0.75             ## a mesh vertex within this of a collider counts as covered (units; ~2 cm)
const FAR := 20.0             ## "travelled far": more than this from where it was (units; ~56 cm)
const VERY_FAR := 60.0        ## "flew across the room"
const TPS := 60.0

var sc: Node                   ## the scenarios node (shared helpers)
var dev: Node
var m: Match
var h                          ## House (untyped: its script loads with the apartment)
var p: Participant
var rc: RemoteController
var out := {"errors": [], "sections": {}}
var _done := {}
var _trk: Tracker
var _static_samples: Array = []   ## audit -> stand: [{type, room, index, tris (root space, facing up), col (AABB, root space)}]
var _want: Array = []


## Per physics tick: peak speed / spin / distance from the start of every prop, awake count, tick cost.
class Tracker extends Node:
	var on := false
	var actors := {}            ## instance id -> true: props moved on purpose (kept out of the bystander numbers)
	var ignore := {}            ## awake and motionless when the test began: not counted as awake while they stay so
	var was_awake := {}         ## instance id -> true: seen awake since begin()
	var asleep_at := {}         ## instance id -> tick (since begin) it was first found asleep again
	var start := {}
	var label := {}
	var vmax := {}
	var wmax := {}
	var dmax := {}
	var phys_ms: Array[float] = []
	var self_ms: Array[float] = []
	var script_ms: Array[float] = []   ## all _physics_process callbacks of a tick (this tracker's own time taken out)
	var step_ms: Array[float] = []     ## end of the callbacks -> first idle callback: navigation sync + the physics server step
	var t_first := 0
	var t_last := 0
	var active_peak := 0
	var awake := 0               ## props really awake (asked from the physics server)
	var awake_flag := 0          ## props whose `sleeping` flag says awake (what the game's own logic sees)
	var awake_peak := 0
	var frames := 0
	var quiet_frames := 0
	var label_fn: Callable

	func begin(p_actors: Array = []) -> void:
		actors.clear()
		for a in p_actors:
			if is_instance_valid(a):
				actors[(a as Object).get_instance_id()] = true
		ignore.clear()
		was_awake.clear()
		asleep_at.clear()
		if is_inside_tree():
			for n in get_tree().get_nodes_in_group("props"):
				var b := n as RigidBody3D
				if b != null and b.is_inside_tree() and not b.freeze and not b.sleeping and not PhysicsServer3D.body_get_state(b.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING) \
						and b.linear_velocity.length() < 0.5:
					ignore[b.get_instance_id()] = true
		start.clear()
		label.clear()
		vmax.clear()
		wmax.clear()
		dmax.clear()
		phys_ms.clear()
		self_ms.clear()
		script_ms.clear()
		step_ms.clear()
		active_peak = 0
		awake = 0
		awake_peak = 0
		frames = 0
		quiet_frames = 0
		on = true

	func add_actor(a: Object) -> void:
		if is_instance_valid(a):
			actors[a.get_instance_id()] = true

	func _physics_process(_dt: float) -> void:
		if not on:
			return
		var t0 := Time.get_ticks_usec()
		frames += 1
		phys_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		active_peak = maxi(active_peak, int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))
		var n_awake := 0
		var n_flag := 0
		for n in get_tree().get_nodes_in_group("props"):
			var b := n as RigidBody3D
			if b == null or not b.is_inside_tree():
				continue
			var id := b.get_instance_id()
			if not start.has(id):
				start[id] = b.global_position
				label[id] = str(label_fn.call(b))
				vmax[id] = 0.0
				wmax[id] = 0.0
				dmax[id] = 0.0
			if not b.freeze:
				# (the engine does not always report a body that fell asleep: ask it. The flag is counted apart.)
				if not b.sleeping:
					n_flag += 1
				if b.sleeping or PhysicsServer3D.body_get_state(b.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING):
					if was_awake.has(id) and not asleep_at.has(id):
						asleep_at[id] = frames
					continue
				was_awake[id] = true
				asleep_at.erase(id)
				var v := b.linear_velocity.length()
				if v > float(vmax[id]):
					vmax[id] = v
				var w := b.angular_velocity.length()
				if w > float(wmax[id]):
					wmax[id] = w
				# props that were already awake and motionless when the test began (a duck bobbing on the bath
				# water) do not count, unless they start to move
				if ignore.has(id) and v < 0.5:
					pass
				else:
					ignore.erase(id)
					n_awake += 1
			var d := b.global_position.distance_to(start[id])
			if d > float(dmax[id]):
				dmax[id] = d
		awake = n_awake
		awake_flag = n_flag
		awake_peak = maxi(awake_peak, n_awake)
		quiet_frames = quiet_frames + 1 if n_awake == 0 else 0
		self_ms.append((Time.get_ticks_usec() - t0) / 1000.0)

	## Called by the probes (first / last physics callback of a tick, first idle callback of the frame).
	func mark(which: int) -> void:
		var now := Time.get_ticks_usec()
		if which == 0:
			t_first = now
		elif which == 1:
			t_last = now
			if on and t_first > 0:
				script_ms.append((t_last - t_first) / 1000.0 - (self_ms[self_ms.size() - 1] if not self_ms.is_empty() else 0.0))
		elif on and t_last > 0:
			step_ms.append((now - t_last) / 1000.0)
			t_last = 0

	## by_* = bystanders (everything not in `actors`), ac_* = the props acted on.
	func stats() -> Dictionary:
		var s := {"props": start.size(), "frames": frames, "awake_end": awake, "awake_flag_end": awake_flag, "awake_peak": awake_peak, "active_peak": active_peak,
			"by_vmax": 0.0, "by_vmax_who": "", "by_wmax": 0.0, "by_dmax": 0.0, "by_dmax_who": "", "by_moved": 0, "by_far": 0, "by_very_far": 0,
			"ac_n": actors.size(), "ac_vmax": 0.0, "ac_vmax_who": "", "ac_wmax": 0.0, "ac_dmax": 0.0, "ac_dmax_who": "", "ac_far": 0, "ac_very_far": 0}
		for id in start:
			var pre := "ac_" if actors.has(id) else "by_"
			var v := float(vmax[id])
			var d := float(dmax[id])
			if v > float(s[pre + "vmax"]):
				s[pre + "vmax"] = v
				s[pre + "vmax_who"] = label[id]
			if d > float(s[pre + "dmax"]):
				s[pre + "dmax"] = d
				s[pre + "dmax_who"] = label[id]
			s[pre + "wmax"] = maxf(float(s[pre + "wmax"]), float(wmax[id]))
			if pre == "by_" and d > 1.0:
				s["by_moved"] = int(s["by_moved"]) + 1
			if d > 20.0:
				s[pre + "far"] = int(s[pre + "far"]) + 1
			if d > 60.0:
				s[pre + "very_far"] = int(s[pre + "very_far"]) + 1
		# the props acted on: when the last of them fell asleep (seconds since begin), how many never did
		var last := 0
		var never := 0
		for id in actors:
			if asleep_at.has(id):
				last = maxi(last, int(asleep_at[id]))
			elif was_awake.has(id):
				never += 1
		s["ac_asleep_s"] = snappedf(last / 60.0, 0.01)
		s["ac_never_asleep"] = never
		var cost := cost_stats()
		for k in cost:
			s[k] = cost[k]
		# who moved most (bystanders and actors alike): [label, distance, peak speed]
		var movers: Array = []
		for id in start:
			if float(dmax[id]) > 1.0:
				movers.append([label[id], snappedf(float(dmax[id]), 0.1), snappedf(float(vmax[id]), 0.1)])
		movers.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
		s["movers"] = movers.slice(0, 8)
		return s

	func cost_stats() -> Dictionary:
		if phys_ms.is_empty():
			return {"phys_ms_mean": 0.0, "phys_ms_p95": 0.0, "phys_ms_max": 0.0, "tracker_ms_mean": 0.0, "script_ms_mean": 0.0, "script_ms_p95": 0.0,
				"step_ms_mean": 0.0, "step_ms_p95": 0.0, "step_ms_max": 0.0}
		var a := phys_ms.duplicate()
		a.sort()
		var sum := 0.0
		for x in a:
			sum += x
		var ssum := 0.0
		for x in self_ms:
			ssum += x
		var sc := _mp(script_ms)
		var st := _mp(step_ms)
		return {"phys_ms_mean": sum / a.size(), "phys_ms_p95": a[mini(a.size() - 1, int(a.size() * 0.95))], "phys_ms_max": a[a.size() - 1],
			"tracker_ms_mean": ssum / maxi(self_ms.size(), 1), "script_ms_mean": sc[0], "script_ms_p95": sc[1], "step_ms_mean": st[0], "step_ms_p95": st[1], "step_ms_max": st[2]}

	## [mean, p95, max] of a list of milliseconds.
	func _mp(list: Array[float]) -> Array:
		if list.is_empty():
			return [0.0, 0.0, 0.0]
		var a := list.duplicate()
		a.sort()
		var sum := 0.0
		for x in a:
			sum += x
		return [sum / a.size(), a[mini(a.size() - 1, int(a.size() * 0.95))], a[a.size() - 1]]


## First / last physics callback of a tick and first idle callback of a frame: time stamps for the Tracker.
class Probe extends Node:
	var trk: Tracker
	var which := 0

	func _physics_process(_dt: float) -> void:
		if which < 2:
			trk.mark(which)

	func _process(_dt: float) -> void:
		if which == 2:
			trk.mark(2)


# --- entry -----------------------------------------------------------------------------------------------

func sc_propstress(p_dev: Node) -> void:
	dev = p_dev
	var want_s := str(dev.args.get("sections", "audit,inventory,settle,stand,walk,books,weapons,push,stream,restore,cost"))
	_want = Array(want_s.replace("+", ",").split(",", false))   # (shot.ps1 splits -Extra on commas: use + there)
	m = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "hallway",
		"time_limit": 99999.0, "score_limit": 99999})
	h = m.house
	p = m.local_participants()[0]
	rc = dev.script_controller(p)
	p.trooper.invulnerable_time = 99999.0
	Interact.dev_ignore_range = true
	Interact.auto_close = false
	_trk = Tracker.new()
	_trk.label_fn = _label
	_trk.process_physics_priority = 1000
	add_child(_trk)
	for k in 3:
		var pr := Probe.new()
		pr.trk = _trk
		pr.which = k
		pr.process_physics_priority = [-100000, 100000, 0][k]
		pr.process_priority = -100000
		add_child(pr)
	out["settings"] = _settings()
	dev.log_line("PS settings %s" % JSON.stringify(out["settings"]))
	# every room in memory (pinned), doors open
	for id in h.recs:
		h.preload_room(id)
	var t := 0.0
	while t < 120.0 and not (h.rooms_loaded.size() == h.recs.size() and h.nav_ready_for(h.recs.keys())):
		await dev.wait(0.25)
		t += 0.25
	h._open_ready_gates(true)
	await dev.wait(1.0)
	dev.log_line("PS rooms loaded: %s after %.1fs, props in group: %d" % [", ".join(h.rooms_loaded.keys()), t, get_tree().get_nodes_in_group("props").size()])
	var plan := [
		["audit", _s_audit, 900.0], ["inventory", _s_inventory, 120.0], ["settle", _s_settle, 160.0], ["stand", _s_stand, 900.0],
		["walk", _s_walk, 600.0], ["books", _s_books, 900.0], ["weapons", _s_weapons, 400.0], ["push", _s_push, 700.0],
		["stream", _s_stream, 240.0], ["restore", _s_restore, 120.0], ["cost", _s_cost, 120.0],
	]
	for st: Array in plan:
		if _want.has(st[0]):
			await _section(st[0], st[1], st[2])
			_write_json()   # after every section: a later crash keeps what was measured
	_trk.on = false
	_write_json()
	dev.log_line("PS DONE sections=%s errors=%s" % [",".join(_want), str(out["errors"])])


func _section(sname: String, fn: Callable, limit_s: float) -> void:
	_done[sname] = false
	dev.log_line("PS >>> %s" % sname)
	var t0 := Time.get_ticks_msec()
	_run(sname, fn)   # not awaited: a script error inside only ends that coroutine
	var t := 0.0
	while not bool(_done[sname]) and t < limit_s:
		await get_tree().process_frame
		t += get_process_delta_time()
	if not bool(_done[sname]):
		dev.log_line("PS !!! section %s did not finish (script error or over %.0f s)" % [sname, limit_s])
		(out["errors"] as Array).append(sname)
	dev.log_line("PS <<< %s (%.1f s game, %.1f s wall)" % [sname, t, (Time.get_ticks_msec() - t0) / 1000.0])


func _run(sname: String, fn: Callable) -> void:
	await fn.call()
	_done[sname] = true


func _settings() -> Dictionary:
	var s := {"quality": Settings.quality, "gravity": ProjectSettings.get_setting("physics/3d/default_gravity"),
		"ticks": Engine.physics_ticks_per_second, "engine": ProjectSettings.get_setting("physics/3d/physics_engine")}
	for k in ["sleep_velocity_threshold", "sleep_time_threshold", "velocity_steps", "position_steps", "bounce_velocity_threshold",
			"baumgarte_stabilization_factor", "penetration_slop", "speculative_contact_distance", "continuous_cd_movement_threshold",
			"continuous_cd_max_penetration", "use_enhanced_internal_edge_removal", "generate_all_kinematic_contacts"]:
		s[k] = ProjectSettings.get_setting("physics/jolt_physics_3d/simulation/" + k)
	for k in ["max_linear_velocity", "max_angular_velocity", "max_bodies", "max_body_pairs", "max_contact_constraints"]:
		s[k] = ProjectSettings.get_setting("physics/jolt_physics_3d/limits/" + k)
	return s


func _write_json() -> void:
	var f := FileAccess.open(str(dev.shots_dir).path_join("propstress.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "\t"))


# --- small helpers -----------------------------------------------------------------------------------------

func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


func _r(x: float, step := 0.01) -> float:
	return snappedf(x, step)


## "type" of a prop: its own prop_type, else "<pile or furniture type>.book" / ".part:<kind>".
func _label(b: Node) -> String:
	var t := str(b.get_meta("prop_type", ""))
	if t == "":
		var par := b.get_parent()
		t = str(par.get_meta("prop_type", "?")) if par != null else "?"
		if b is BookProp:
			t += ".book"
		elif b is PhysicsProp:
			t += ".part:" + str((b as PhysicsProp).kind)
	elif b is BookProp:
		t += "(book)"
	return t


func _props_in(room: String) -> Array:
	var list: Array = []
	for n in get_tree().get_nodes_in_group("props"):
		var b := n as PhysicsProp
		if b != null and b.is_inside_tree() and not b.broken and (room == "" or str(h.room_of(b.global_position)) == room):
			list.append(b)
	return list


## Wakes props (where they are): untyped on purpose, a prop may have been freed since the list was made.
func _wake(list: Array) -> void:
	for b in list:
		if is_instance_valid(b) and not (b as PhysicsProp).freeze and not (b as PhysicsProp).broken:
			if (b as Object).has_method("wake"):
				(b as Object).call("wake")   # the game's own way (the per-tick callback follows)
			else:
				(b as PhysicsProp).sleeping = false


func _teleport(pw: Pawn, pos: Vector3) -> void:
	if pw.has_method("teleport_to"):
		pw.call("teleport_to", Transform3D(pw.global_basis, pos))   # the game's own way: a jump, not a sweep
	else:
		pw.global_position = pos
	pw.velocity = Vector3.ZERO
	pw.reset_physics_interpolation()


func _floor_y(at: Vector3, exclude: Array[RID] = []) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 120.0, Layers.WORLD, exclude)
	var hit := m.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if not hit.is_empty() else at.y


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Waits until no prop has been awake for half a second (or max_s). Returns the game seconds it took.
func _settle(max_s: float) -> float:
	var t := 0.0
	while t < max_s:
		await get_tree().physics_frame
		t += 1.0 / TPS
		if _trk.quiet_frames >= 30:
			return maxf(t - 0.5, 0.0)
	return max_s


## Which props are awake right now: "label xN (fastest v units/s, w rad/s)" for the commonest labels.
func _awake_who() -> String:
	var n := {}
	var vmax := {}
	var wmax := {}
	for b in get_tree().get_nodes_in_group("props"):
		var rb := b as RigidBody3D
		if rb == null or rb.sleeping or rb.freeze or PhysicsServer3D.body_get_state(rb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING):
			continue
		var lab := _label(rb)
		n[lab] = int(n.get(lab, 0)) + 1
		vmax[lab] = maxf(float(vmax.get(lab, 0.0)), rb.linear_velocity.length())
		wmax[lab] = maxf(float(wmax.get(lab, 0.0)), rb.angular_velocity.length())
	var keys := n.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(n[a]) > int(n[b]))
	var parts: Array = []
	for lab: String in keys.slice(0, 6):
		parts.append("%s x%d (%.2f u/s, %.2f rad/s)" % [lab, int(n[lab]), float(vmax[lab]), float(wmax[lab])])
	return ", ".join(parts) if not parts.is_empty() else "nothing"


func _log_stats(tag: String, s: Dictionary, extra := "") -> void:
	dev.log_line("PS %s: bystanders vmax %.1f (%s) dmax %.1f (%s) moved>1: %d far>%d: %d very_far>%d: %d | actors n=%d vmax %.1f wmax %.1f dmax %.1f far %d very_far %d | awake end %d (flagged %d) peak %d | tick: scripts %.3f ms (p95 %.3f), server step %.3f ms (p95 %.3f, max %.3f); worst tick per second %.3f ms mean, %.3f max (tracker %.3f) %s" % [
		tag, float(s.by_vmax), str(s.by_vmax_who), float(s.by_dmax), str(s.by_dmax_who), int(s.by_moved), int(FAR), int(s.by_far), int(VERY_FAR), int(s.by_very_far),
		int(s.ac_n), float(s.ac_vmax), float(s.ac_wmax), float(s.ac_dmax), int(s.ac_far), int(s.ac_very_far), int(s.awake_end), int(s.awake_flag_end), int(s.awake_peak),
		float(s.script_ms_mean), float(s.script_ms_p95), float(s.step_ms_mean), float(s.step_ms_p95), float(s.step_ms_max),
		float(s.phys_ms_mean), float(s.phys_ms_max), float(s.tracker_ms_mean), extra])
	if int(s.awake_end) > 0:
		dev.log_line("PS   still awake: %s" % _awake_who())


func _sec(sname: String) -> Dictionary:
	if not (out["sections"] as Dictionary).has(sname):
		out["sections"][sname] = {}
	return out["sections"][sname]


# --- shapes and meshes (audit) -------------------------------------------------------------------------------

var _aabb_cache := {}


func _shape_aabb(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var sz := (shape as BoxShape3D).size
		return AABB(-sz * 0.5, sz)
	if shape is SphereShape3D:
		var r := (shape as SphereShape3D).radius
		return AABB(-Vector3.ONE * r, Vector3.ONE * r * 2.0)
	if shape is CylinderShape3D:
		var cy := shape as CylinderShape3D
		return AABB(Vector3(-cy.radius, -cy.height * 0.5, -cy.radius), Vector3(cy.radius * 2.0, cy.height, cy.radius * 2.0))
	if shape is CapsuleShape3D:
		var cp := shape as CapsuleShape3D
		return AABB(Vector3(-cp.radius, -cp.height * 0.5, -cp.radius), Vector3(cp.radius * 2.0, cp.height, cp.radius * 2.0))
	var key := shape.get_instance_id()
	if _aabb_cache.has(key):
		return _aabb_cache[key]
	var bb := AABB()
	if shape is ConvexPolygonShape3D:
		var pts := (shape as ConvexPolygonShape3D).points
		if pts.size() > 0:
			bb = AABB(pts[0], Vector3.ZERO)
			for q in pts:
				bb = bb.expand(q)
	elif shape is ConcavePolygonShape3D:
		var faces := (shape as ConcavePolygonShape3D).get_faces()
		if faces.size() > 0:
			bb = AABB(faces[0], Vector3.ZERO)
			for q in faces:
				bb = bb.expand(q)
	_aabb_cache[key] = bb
	return bb


func _shape_kind(shape: Shape3D) -> String:
	if shape is BoxShape3D:
		return "box"
	if shape is SphereShape3D:
		return "sphere"
	if shape is CylinderShape3D:
		return "cylinder"
	if shape is CapsuleShape3D:
		return "capsule"
	if shape is ConvexPolygonShape3D:
		return "convex"
	if shape is ConcavePolygonShape3D:
		return "trimesh"
	return shape.get_class()


## Distance from a point (shape-local) to the shape; 0 inside. Convex hulls / trimeshes: their bounding box.
func _dist_out(shape: Shape3D, q: Vector3) -> float:
	if shape is BoxShape3D:
		var hf := (shape as BoxShape3D).size * 0.5
		return Vector3(maxf(absf(q.x) - hf.x, 0.0), maxf(absf(q.y) - hf.y, 0.0), maxf(absf(q.z) - hf.z, 0.0)).length()
	if shape is SphereShape3D:
		return maxf(q.length() - (shape as SphereShape3D).radius, 0.0)
	if shape is CylinderShape3D:
		var cy := shape as CylinderShape3D
		return Vector2(maxf(Vector2(q.x, q.z).length() - cy.radius, 0.0), maxf(absf(q.y) - cy.height * 0.5, 0.0)).length()
	if shape is CapsuleShape3D:
		var cp := shape as CapsuleShape3D
		var hh := maxf(cp.height * 0.5 - cp.radius, 0.0)
		return maxf(q.distance_to(Vector3(0.0, clampf(q.y, -hh, hh), 0.0)) - cp.radius, 0.0)
	var bb := _shape_aabb(shape)
	var c := bb.get_center()
	var e := bb.size * 0.5
	return Vector3(maxf(absf(q.x - c.x) - e.x, 0.0), maxf(absf(q.y - c.y) - e.y, 0.0), maxf(absf(q.z - c.z) - e.z, 0.0)).length()


func _path_of(n: Node, root: Node) -> String:
	var parts: Array = []
	var a := n
	while a != null and a != root and parts.size() < 6:
		var nm := str(a.name)
		parts.push_front(nm if not nm.begins_with("@") else a.get_class().left(4))
		a = a.get_parent()
	return "/".join(parts)


## Walks a subtree that may be outside the scene tree: collision shapes, visible meshes and bodies, each with
## its transform in `root` space. body = nearest solid body above (never an Area3D).
func _collect(n: Node, xf: Transform3D, body: Node, in_area: bool, shapes: Array, meshes: Array, bodies: Array, counts: Dictionary) -> void:
	for c in n.get_children():
		var cx := xf
		if c is Node3D:
			if not (c as Node3D).visible and not (c is CollisionObject3D) and not (c is CollisionShape3D):
				continue
			cx = xf * (c as Node3D).transform
		var b := body
		var ia := in_area
		if c is Area3D:
			ia = true
			counts["areas"] = int(counts.get("areas", 0)) + 1
		elif c is CollisionObject3D:
			ia = false
			b = c
			bodies.append({"node": c, "xf": cx, "parent": body})
		if c is CollisionShape3D:
			var cs := c as CollisionShape3D
			if cs.shape != null and not cs.disabled and not ia and b != null:
				shapes.append({"shape": cs.shape, "xf": cx, "body": b})
		elif c is MeshInstance3D:
			if (c as MeshInstance3D).mesh != null:
				meshes.append({"mi": c, "xf": cx, "body": b})
		elif c is MultiMeshInstance3D:
			counts["multimesh"] = int(counts.get("multimesh", 0)) + 1
		_collect(c, cx, b, ia, shapes, meshes, bodies, counts)


## Collider-vs-visual audit of one built subtree (a prop, a pile, a room shell). Everything in root space.
func _audit_tree(root: Node3D, tag: String, keep_tris := false) -> Dictionary:
	var shapes: Array = []
	var meshes: Array = []
	var bodies: Array = []
	var counts := {}
	var rootbody: Node = root if (root is CollisionObject3D and not (root is Area3D)) else null
	if rootbody != null:
		bodies.append({"node": root, "xf": Transform3D.IDENTITY, "parent": null})
	_collect(root, Transform3D.IDENTITY, rootbody, false, shapes, meshes, bodies, counts)
	var col := AABB()
	var col_has := false
	var thin: Array = []
	var kinds := {}
	for s: Dictionary in shapes:
		var la := _shape_aabb(s.shape)
		s["inv"] = (s.xf as Transform3D).affine_inverse()
		s["aabb"] = (s.xf as Transform3D) * la
		col = (s.aabb as AABB) if not col_has else col.merge(s.aabb)
		col_has = true
		var k := _shape_kind(s.shape)
		kinds[k] = int(kinds.get(k, 0)) + 1
		var mn := minf(la.size.x, minf(la.size.y, la.size.z))
		if mn < 0.6:
			thin.append({"kind": k, "ext": _v(la.size), "at": _v((s.aabb as AABB).get_center()), "dynamic": s.body is RigidBody3D})
	var vis := AABB()
	var vis_has := false
	var uncovered: Array = []
	var tris := PackedVector3Array()
	for me: Dictionary in meshes:
		var mi: MeshInstance3D = me.mi
		var faces := mi.mesh.get_faces()
		var n := faces.size()
		if n < 3:
			continue
		var xf: Transform3D = me.xf
		if keep_tris:
			var k := 0
			while k + 2 < n:
				var a := xf * faces[k]
				var b2 := xf * faces[k + 1]
				var c2 := xf * faces[k + 2]
				if absf((b2 - a).cross(c2 - a).normalized().y) > 0.35:
					tris.append(a)
					tris.append(b2)
					tris.append(c2)
				k += 3
		var step := maxi(1, n / 240)
		var bb := AABB(xf * faces[0], Vector3.ZERO)
		var pts := PackedVector3Array()
		var i := 0
		while i < n:
			var w := xf * faces[i]
			pts.append(w)
			bb = bb.expand(w)
			i += step
		vis = bb if not vis_has else vis.merge(bb)
		vis_has = true
		var near: Array = []
		var grown := bb.grow(TOL + 0.01)
		for s: Dictionary in shapes:
			if grown.intersects(s.aabb):
				near.append(s)
		var n_out := 0
		var max_out := 0.0
		var ob := AABB()
		var ob_has := false
		for w in pts:
			var best := 1.0e9
			for s: Dictionary in near:
				var d := _dist_out(s.shape, (s.inv as Transform3D) * w)
				if d < best:
					best = d
					if d <= 0.0:
						break
			if best > TOL:
				n_out += 1
				max_out = maxf(max_out, minf(best, 999.0))
				if ob_has:
					ob = ob.expand(w)
				else:
					ob = AABB(w, Vector3.ZERO)
					ob_has = true
		var frac := float(n_out) / float(pts.size())
		if ob_has and frac >= 0.25 and max_out >= 1.0 and ob.get_longest_axis_size() >= 1.5:
			uncovered.append({"path": _path_of(mi, root), "at": _v(ob.get_center()), "ext": _v(ob.size), "frac": _r(frac), "max_out": _r(max_out),
				"under_body": (me.body as Node).get_class() if me.body != null else "none"})
	var nested: Array = []
	var blist: Array = []
	for bd: Dictionary in bodies:
		var bn: CollisionObject3D = bd.node
		blist.append({"class": bn.get_class(), "script": _script_name(bn), "layer": bn.collision_layer, "mask": bn.collision_mask})
		if bd.parent != null:
			nested.append({"child": bn.get_class() + ":" + _script_name(bn), "parent": (bd.parent as Node).get_class() + ":" + _script_name(bd.parent),
				"child_layer": bn.collision_layer, "child_mask": bn.collision_mask})
	var over := Vector3.ZERO
	if col_has and vis_has:
		over = Vector3(maxf(maxf(vis.position.x - col.position.x, col.end.x - vis.end.x), 0.0), maxf(maxf(vis.position.y - col.position.y, col.end.y - vis.end.y), 0.0),
			maxf(maxf(vis.position.z - col.position.z, col.end.z - vis.end.z), 0.0))
	var res := {"tag": tag, "n_mesh": meshes.size(), "n_shape": shapes.size(), "shape_kinds": kinds, "bodies": blist, "nested": nested, "thin": thin,
		"uncovered": uncovered, "areas": int(counts.get("areas", 0)), "multimesh": int(counts.get("multimesh", 0)),
		"vis": [_v(vis.position), _v(vis.size)] if vis_has else [], "col": [_v(col.position), _v(col.size)] if col_has else [], "overshoot": _v(over)}
	if keep_tris:
		res["_tris"] = tris
		res["_col"] = col
	return res


func _script_name(n: Object) -> String:
	var s: Variant = n.get_script()
	if s == null:
		return ""
	var gn := str((s as Script).get_global_name())
	return gn if gn != "" else str((s as Script).resource_path).get_file().get_basename()


## Section "audit": every room's shell + decor and every prop of every room, built again outside the tree (so
## each part still has its own mesh) and compared with its colliders. No simulation.
func _s_audit() -> void:
	var res := _sec("audit")
	res["tol"] = TOL
	res["rooms"] = {}
	res["types"] = {}
	var prev_mood: Variant = Lighting.current
	for id: String in h.recs:
		var rec: Dictionary = h.recs[id]
		var room: Dictionary = rec.room
		var size: Vector3 = rec["size"]
		Lighting.current = Lighting.mood_of(room)
		var scratch := Node3D.new()
		MapBuilder._room(room, size, scratch)
		var a := _audit_tree(scratch, "shell:" + id)
		scratch.free()
		# keep what a toy can reach: inside the room box; flat things on walls / the ceiling are listed apart
		var real: Array = []
		var flat := 0
		var outside := 0
		var hw := size.x * 0.5
		var hd := size.z * 0.5
		for u: Dictionary in a.uncovered:
			var at := Vector3(u.at[0], u.at[1], u.at[2])
			var sz := Vector3(u.ext[0], u.ext[1], u.ext[2])
			if absf(at.x) > hw + 1.0 or absf(at.z) > hd + 1.0 or at.y < -1.0 or at.y > size.y + 1.0:
				outside += 1
				continue
			var mn := minf(sz.x, minf(sz.y, sz.z))
			var near_wall := hw - absf(at.x) < 3.0 or hd - absf(at.z) < 3.0 or size.y - at.y < 6.0 or at.y < 1.0
			if near_wall and mn <= 2.6 and float(u.max_out) <= 3.0:
				flat += 1
				continue
			real.append(u)
		real.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.ext[0]) * float(x.ext[1]) * float(x.ext[2]) > float(y.ext[0]) * float(y.ext[1]) * float(y.ext[2]))
		res["rooms"][id] = {"room_size": _v(size), "n_mesh": a.n_mesh, "n_shape": a.n_shape, "shape_kinds": a.shape_kinds, "uncovered": real, "flat_on_walls": flat,
			"outside_room": outside, "thin": a.thin, "nested": a.nested, "areas": a.areas, "multimesh": a.multimesh, "props": []}
		dev.log_line("PS audit shell %s: %d meshes, %d shapes %s, uncovered in reach: %d (flat on walls %d, outside the room %d), thin shapes %d, nested bodies %d" % [
			id, a.n_mesh, a.n_shape, str(a.shape_kinds), real.size(), flat, outside, (a.thin as Array).size(), (a.nested as Array).size()])
		for k in mini(real.size(), 12):
			var u: Dictionary = real[k]
			dev.log_line("PS   shell %s uncovered: %s at %s size %s (%.0f%% of its vertices, up to %.1f out)" % [id, str(u.path), str(u.at), str(u.ext), float(u.frac) * 100.0, float(u.max_out)])
		await get_tree().process_frame
		# the room's props, as the house builds them
		var rng := RandomNumberGenerator.new()
		rng.seed = hash((rec.map as Dictionary).get("name", "room"))
		var idx := 0
		for pe: Dictionary in (rec.map as Dictionary).get("props", []):
			var type := str(pe.get("type", "block"))
			var body: Node3D = PropCatalog.build(type, pe.get("params", {}), rng)
			var is_static := body is StaticBody3D
			var first: bool = not (res["types"] as Dictionary).has(type)
			var pa := _audit_tree(body, type, is_static and first)
			if is_static and first and pa.has("_tris"):
				_static_samples.append({"type": type, "room": id, "index": idx, "tris": pa["_tris"], "col": pa["_col"]})
			pa.erase("_tris")
			pa.erase("_col")
			pa["room"] = id
			pa["index"] = idx
			pa["root"] = body.get_class() + (":" + _script_name(body) if _script_name(body) != "" else "")
			pa["pos"] = MapBuilder.v3(pe.get("pos"))
			pa["pos"] = _v(pa["pos"])
			(res["rooms"][id]["props"] as Array).append(pa)
			if first:
				res["types"][type] = {"count": 0, "root": pa.root, "uncovered": 0, "worst": {}, "nested": 0, "thin": 0, "overshoot": pa.overshoot, "n_shape": pa.n_shape, "n_mesh": pa.n_mesh}
			var tr: Dictionary = res["types"][type]
			tr["count"] = int(tr["count"]) + 1
			if first:
				tr["uncovered"] = (pa.uncovered as Array).size()
				tr["nested"] = (pa.nested as Array).size()
				tr["thin"] = (pa.thin as Array).size()
				var worst := {}
				var wv := 0.0
				for u: Dictionary in pa.uncovered:
					var vol := float(u.ext[0]) * float(u.ext[1]) * float(u.ext[2])
					if vol >= wv:
						wv = vol
						worst = u
				tr["worst"] = worst
				if (pa.uncovered as Array).size() > 0 or (pa.nested as Array).size() > 0 or pa.n_shape == 0:
					dev.log_line("PS   prop %s (%s, %s): %d meshes / %d shapes, uncovered parts %d, nested bodies %d%s" % [type, id, pa.root, pa.n_mesh, pa.n_shape,
						(pa.uncovered as Array).size(), (pa.nested as Array).size(),
						(" worst at %s size %s up to %.1f out" % [str(worst.at), str(worst.ext), float(worst.max_out)]) if not worst.is_empty() else ""])
			body.free()
			idx += 1
			if idx % 6 == 0:
				await get_tree().process_frame
	Lighting.current = prev_mood
	# totals
	var t_unc := 0
	var t_types := 0
	var t_nested := 0
	var t_noshape := 0
	for type: String in res["types"]:
		var tr: Dictionary = res["types"][type]
		if int(tr.uncovered) > 0:
			t_types += 1
			t_unc += int(tr.uncovered)
		if int(tr.nested) > 0:
			t_nested += 1
		if int(tr.n_shape) == 0:
			t_noshape += 1
	var t_shell := 0
	for id: String in res["rooms"]:
		t_shell += (res["rooms"][id]["uncovered"] as Array).size()
	res["totals"] = {"prop_types": (res["types"] as Dictionary).size(), "types_with_uncovered_parts": t_types, "uncovered_prop_parts": t_unc,
		"types_with_nested_bodies": t_nested, "types_without_collider": t_noshape, "uncovered_shell_parts": t_shell}
	dev.log_line("PS audit TOTAL: %s" % JSON.stringify(res["totals"]))


# --- inventory (live props: mass, material, damping, shapes) ---------------------------------------------------

func _s_inventory() -> void:
	var res := _sec("inventory")
	var by := {}
	var rows: Array = []
	for b: PhysicsProp in _props_in(""):
		var lab := _label(b)
		var col := AABB()
		var has := false
		var ns := 0
		var kinds := {}
		var sub := 0
		for c in b.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape != null:
				var bb := (c as CollisionShape3D).transform * _shape_aabb((c as CollisionShape3D).shape)
				col = bb if not has else col.merge(bb)
				has = true
				ns += 1
				var k := _shape_kind((c as CollisionShape3D).shape)
				kinds[k] = int(kinds.get(k, 0)) + 1
		for c in b.find_children("*", "CollisionObject3D", true, false):
			if not (c is Area3D):
				sub += 1
		var pm := b.physics_material_override
		var row := {"label": lab, "room": str(h.room_of(b.global_position)), "kind": b.kind, "mass": _r(b.mass, 0.001), "hp": b.max_hp if b.max_hp < 1.0e9 else -1.0,
			"friction": pm.friction if pm else -1.0, "bounce": pm.bounce if pm else -1.0, "lin_damp": b.linear_damp, "ang_damp": b.angular_damp,
			"gravity_scale": b.gravity_scale, "ccd": b.continuous_cd, "layer": b.collision_layer, "mask": b.collision_mask, "freeze": b.freeze,
			"shapes": ns, "shape_kinds": kinds, "ext": _v(col.size), "min_extent": _r(minf(col.size.x, minf(col.size.y, col.size.z))), "sub_bodies": sub,
			"y": _r(b.global_position.y)}
		rows.append(row)
		if not by.has(lab):
			by[lab] = {"n": 0, "kind": b.kind, "mass_min": 1.0e9, "mass_max": 0.0, "min_extent": 1.0e9, "bounce": row.bounce, "friction": row.friction,
				"lin_damp": row.lin_damp, "ang_damp": row.ang_damp, "gravity_scale": row.gravity_scale, "ccd": row.ccd, "sub_bodies": sub, "shape_kinds": kinds, "layer": row.layer, "mask": row.mask}
		var e: Dictionary = by[lab]
		e["n"] = int(e["n"]) + 1
		e["mass_min"] = minf(float(e["mass_min"]), b.mass)
		e["mass_max"] = maxf(float(e["mass_max"]), b.mass)
		e["min_extent"] = minf(float(e["min_extent"]), float(row.min_extent))
		e["sub_bodies"] = maxi(int(e["sub_bodies"]), sub)
	res["props"] = rows
	res["by_type"] = by
	var keys := by.keys()
	keys.sort()
	for lab: String in keys:
		var e: Dictionary = by[lab]
		dev.log_line("PS inv %-28s n=%3d %-11s mass %.3f..%.3f kg  thin %.2f  fric %.2f bounce %.2f  damp %.2f/%.2f g x%.2f ccd %s  layer %d mask %d  shapes %s%s" % [lab, int(e.n), str(e.kind),
			float(e.mass_min), float(e.mass_max), float(e.min_extent), float(e.friction), float(e.bounce), float(e.lin_damp), float(e.ang_damp), float(e.gravity_scale), str(e.ccd),
			int(e.layer), int(e.mask), str(e.shape_kinds), ("  SUB-BODIES %d" % int(e.sub_bodies)) if int(e.sub_bodies) > 0 else ""])
	# pawns: what pushes and stands on props
	var pawns := {}
	var kinds_all: Array = ["trooper"]
	kinds_all.append_array(ToyRegistry.available())
	for kind: String in kinds_all:
		var pw: Pawn = p.trooper if kind == "trooper" else ToyRegistry.create(kind)
		if pw == null:
			continue
		if kind != "trooper":
			pw.net_id = m._alloc_net_id()
			m.pawns_root.add_child(pw)
			pw.global_position = Vector3(0, -200, 0)
		var shp := ""
		for c in pw.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape != null:
				var la := _shape_aabb((c as CollisionShape3D).shape)
				shp = "%s %s at y %.2f" % [_shape_kind((c as CollisionShape3D).shape), str(_v(la.size)), (c as CollisionShape3D).position.y]
		pawns[kind] = {"body_mass": pw.body_mass, "shape": shp, "safe_margin": pw.safe_margin, "floor_snap": pw.floor_snap_length, "layer": pw.collision_layer, "mask": pw.collision_mask,
			"step_height": pw.get("step_height") if pw.get("step_height") != null else 0.75, "gravity": pw.gravity}
		dev.log_line("PS pawn %-8s mass %.2f kg  %s  margin %.3f snap %.2f step %s  layer %d mask %d" % [kind, pw.body_mass, shp, pw.safe_margin, pw.floor_snap_length,
			str(pawns[kind].step_height), pw.collision_layer, pw.collision_mask])
		if kind != "trooper":
			pw.queue_free()
	res["pawns"] = pawns
	await _ticks(3)


# --- settle: wake every prop of a room where it was built ------------------------------------------------------

## Props that overlap something solid where they stand (shape shrunk 4 %): spawned inside each other / furniture.
func _overlaps(list: Array) -> Array:
	var found: Array = []
	var space := m.get_world_3d().direct_space_state
	for b: PhysicsProp in list:
		for c in b.get_children():
			if not (c is CollisionShape3D) or (c as CollisionShape3D).shape == null:
				continue
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = (c as CollisionShape3D).shape
			q.transform = (c as CollisionShape3D).global_transform.scaled_local(Vector3.ONE * 0.96)
			q.collision_mask = Layers.WORLD | Layers.PROPS
			q.exclude = [b.get_rid()]
			q.margin = 0.0
			var hits := space.intersect_shape(q, 4)
			for hit: Dictionary in hits:
				var o: Object = hit.collider
				if o == null or o == b:
					continue
				found.append({"prop": _label(b), "with": _label(o as Node) if o is PhysicsProp else (o as Node).get_class() + ":" + str((o as Node).get_meta("prop_type", (o as Node).name)),
					"at": _v(b.global_position)})
				break
	return found


func _s_settle() -> void:
	var res := _sec("settle")
	# first, nothing touched: what is awake and moving by itself right after the flat is loaded
	var awake0: Array = []
	for b in _props_in(""):
		if not (b as PhysicsProp).sleeping and not (b as PhysicsProp).freeze:
			awake0.append(_label(b))
	_trk.begin()
	await _ticks(240)
	var s0 := _trk.stats()
	s0["awake_at_load"] = awake0.size()
	s0["awake_at_load_who"] = awake0.slice(0, 30)
	res["idle"] = s0
	_log_stats("idle flat, nothing touched (4 s)", s0, "| awake by themselves at load: %d %s | movers %s" % [awake0.size(), str(awake0.slice(0, 12)), str(s0.movers)])
	for id: String in h.recs:
		var list := _props_in(id)
		var ov := _overlaps(list)
		_trk.begin()
		await _ticks(2)
		_wake(list)
		var t := await _settle(8.0)
		var s := _trk.stats()
		s["sleep_s"] = _r(t)
		s["overlaps"] = ov.size()
		s["overlap_list"] = ov.slice(0, 40)
		res[id] = s
		_log_stats("settle %s (%d props woken where they were built)" % [id, list.size()], s, "| asleep after %.2f s | overlapping at build: %d | movers %s" % [t, ov.size(), str(s.movers)])
		for k in mini(ov.size(), 6):
			dev.log_line("PS   overlap %s: %s with %s at %s" % [id, str(ov[k].prop), str(ov[k]["with"]), str(ov[k].at)])
	_trk.on = false


# --- cost: the physics tick, idle and with every prop awake -------------------------------------------------------

func _s_cost() -> void:
	var res := _sec("cost")
	var idle: Array[float] = []
	for i in 180:
		await get_tree().physics_frame
		idle.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	idle.sort()
	var isum := 0.0
	for x in idle:
		isum += x
	res["idle_ms_mean"] = _r(isum / idle.size(), 0.001)
	res["idle_ms_p95"] = _r(idle[int(idle.size() * 0.95)], 0.001)
	res["idle_active"] = int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
	# worst case: every prop of the flat awake at once (a kick up, so they really move)
	var list := _props_in("")
	_trk.begin()
	_wake(list)
	for b: PhysicsProp in list:
		if not b.freeze:
			b.linear_velocity = Vector3(0, 6.0, 0)
	var busy: Array[float] = []
	var act: Array[int] = []
	var asleep_at := -1.0
	for i in 600:
		await get_tree().physics_frame
		busy.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		var a := int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
		act.append(a)
		var awake := 0
		for b in list:
			if is_instance_valid(b) and not (b as PhysicsProp).sleeping and not (b as PhysicsProp).freeze \
					and not PhysicsServer3D.body_get_state((b as PhysicsProp).get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING):
				awake += 1
		if awake == 0 and asleep_at < 0.0:
			asleep_at = i / TPS
			break
	var first := busy.slice(0, mini(busy.size(), 120))
	var fsum := 0.0
	var fmax := 0.0
	for x in first:
		fsum += x
		fmax = maxf(fmax, x)
	var half := busy.slice(0, mini(busy.size(), 30))
	var hsum := 0.0
	for x in half:
		hsum += x
	res["all_awake_ms_mean_half_s"] = _r(hsum / maxi(half.size(), 1), 0.001)
	res["all_awake_props"] = list.size()
	res["all_awake_ms_mean_2s"] = _r(fsum / maxi(first.size(), 1), 0.001)
	res["all_awake_ms_max_2s"] = _r(fmax, 0.001)
	res["all_awake_active_peak"] = act.max() if not act.is_empty() else 0
	res["all_asleep_after_s"] = _r(asleep_at)
	var kc := _trk.cost_stats()
	_trk.on = false
	res["kick_script_ms_mean"] = _r(float(kc.script_ms_mean), 0.001)
	res["kick_step_ms_mean"] = _r(float(kc.step_ms_mean), 0.001)
	res["kick_step_ms_p95"] = _r(float(kc.step_ms_p95), 0.001)
	res["kick_step_ms_max"] = _r(float(kc.step_ms_max), 0.001)
	dev.log_line("PS cost: with every prop kicked awake, per tick: scripts %.3f ms, server step %.3f ms mean (p95 %.3f, max %.3f)" % [float(kc.script_ms_mean), float(kc.step_ms_mean), float(kc.step_ms_p95), float(kc.step_ms_max)])
	var left := 0
	for b in list:
		if is_instance_valid(b) and not (b as PhysicsProp).freeze and not PhysicsServer3D.body_get_state((b as PhysicsProp).get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING):
			left += 1
	res["awake_after_10s"] = left
	dev.log_line("PS cost: awake 10 s after the kick: %d (%s)" % [left, _awake_who()])
	dev.log_line("PS cost: idle physics tick %.3f ms mean (p95 %.3f, %d active bodies) | %d props woken + kicked: %.3f ms mean over the first 0.5 s, %.3f ms mean / %.3f ms max over the first 2 s, peak active %d, all asleep after %s s" % [
		float(res.idle_ms_mean), float(res.idle_ms_p95), int(res.idle_active), list.size(), float(res.all_awake_ms_mean_half_s), float(res.all_awake_ms_mean_2s), float(res.all_awake_ms_max_2s), int(res.all_awake_active_peak),
		("%.2f" % asleep_at) if asleep_at >= 0.0 else ">10"])


# --- books: pull every book of a shelf, open them, close them ------------------------------------------------------

func _book_ids(room: String) -> Array:
	var ids: Array = []
	for id: String in Interact.live_ids():
		if id.begins_with(room + ".book_") and not id.ends_with(".item"):
			var n = Interact.find(id)
			if n != null and n.get("book") != null:
				ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return int(a.get_slice("_", a.get_slice_count("_") - 1)) < int(b.get_slice("_", b.get_slice_count("_") - 1)))
	return ids


func _s_books() -> void:
	var res := _sec("books")
	var cap := int(dev.args.get("maxbooks", "9999"))
	for room: String in ["bedroom", "living_room"]:
		var ids := _book_ids(room)
		if ids.is_empty():
			dev.log_line("PS books %s: no pullable books" % room)
			continue
		if ids.size() > cap:
			ids = ids.slice(0, cap)
		# stand in front of the shelf like a player would (4 units out from the first book's spine)
		var first: BookProp = Interact.find(ids[0]).book
		var fb := first.global_basis * first.frame.basis
		var outd := -fb.x
		outd.y = 0.0
		outd = outd.normalized()
		var stand := first.global_position + outd * (first.book_w * 0.5 + 5.0)
		stand.y = _floor_y(stand) + 0.2
		_teleport(p.trooper, stand)
		rc.set_aim(Pawn.yaw_of(-outd), 0.0)
		await dev.wait(0.5)
		var books: Array = []
		var from := {}
		for id: String in ids:
			var n0 = Interact.find(id)
			if n0 == null or not is_instance_valid(n0.book):
				continue
			books.append(n0.book)
			from[id] = (n0.book as Node3D).global_position
		# --- one at a time first (what a player does): the lowest, a middle and the highest book, each left to
		# land and fall asleep on a clear floor
		var singles: Array = []
		for pick: int in [2, ids.size() / 2, ids.size() - 1]:
			var sid: String = ids[pick]
			var sn = Interact.find(sid)
			if sn == null or not is_instance_valid(sn.book) or bool(Interact.get_state(sid).get("pulled", false)):
				continue
			var sb: BookProp = sn.book
			var s_from := sb.global_position
			_trk.begin([sb])
			if not Interact.server_try(p.trooper, sid, "pull"):
				continue
			await dev.wait(0.6)
			var st1 := await _settle(12.0)
			var ss := _trk.stats()
			var s_out := Vector2(sb.global_position.x - s_from.x, sb.global_position.z - s_from.z).length()
			var s_up := s_from.y - sb.book_h * 0.5 - _floor_y(Vector3(sb.global_position.x, s_from.y, sb.global_position.z), [sb.get_rid()])
			var s_slide := sb.book_w + 1.5   # (about how far it is drawn out before it is let go)
			singles.append({"id": sid, "shelf_height": _r(s_up), "landed_out": _r(s_out), "beyond_slide_out": _r(s_out - s_slide), "book_vmax": _r(float(ss.ac_vmax)),
				"book_wmax": _r(float(ss.ac_wmax)), "others_vmax": _r(float(ss.by_vmax)), "others_moved": int(ss.by_moved), "asleep_s": float(ss.ac_asleep_s), "never_asleep": int(ss.ac_never_asleep)})
			dev.log_line("PS books %s single pull %s from a shelf %.1f up: landed %.1f from its place (%.1f beyond where it is let go), peak %.1f u/s, %.1f rad/s, asleep after %.2f s%s | others: fastest %.1f u/s, moved>1: %d" % [
				room, sid, s_up, s_out, s_out - s_slide, float(ss.ac_vmax), float(ss.ac_wmax), float(ss.ac_asleep_s), " (NOT asleep)" if int(ss.ac_never_asleep) > 0 else "", float(ss.by_vmax), int(ss.by_moved)])
		res[room + "_single"] = singles
		# --- pull ---
		_trk.begin()
		var pulled := 0
		for id: String in ids:
			var n = Interact.find(id)
			if n == null:
				continue
			_trk.add_actor(n.book)
			if Interact.server_try(p.trooper, id, "pull"):
				pulled += 1
			await dev.wait(0.9)
		var t := await _settle(15.0)
		var s := _trk.stats()
		# where each pulled book ended: how far out from its place on the shelf (horizontal), how high above the floor
		var out_max := 0.0
		var out_sum := 0.0
		var flew := 0
		var high := 0
		for id: String in ids:
			var n = Interact.find(id)
			if n == null or not is_instance_valid(n.book):
				continue
			if not from.has(id):
				continue
			var bk: BookProp = n.book
			var f: Vector3 = from[id]
			var hd := Vector2(bk.global_position.x - f.x, bk.global_position.z - f.z).length()
			out_max = maxf(out_max, hd)
			out_sum += hd
			if hd > 30.0:
				flew += 1
			if bk.global_position.y - _floor_y(bk.global_position, [bk.get_rid()]) > 6.0:
				high += 1
		s["pulled"] = pulled
		s["sleep_s"] = _r(t)
		dev.log_line("PS books %s PULL: all pulled books asleep %.2f s after the first pull (last pull at %.1f s); never asleep: %d" % [room, float(s.ac_asleep_s), pulled * 0.9, int(s.ac_never_asleep)])
		s["land_out_mean"] = _r(out_sum / maxi(pulled, 1))
		s["land_out_max"] = _r(out_max)
		s["landed_over_30_out"] = flew
		s["ended_off_the_floor"] = high
		res[room + "_pull"] = s
		_log_stats("books %s PULL x%d" % [room, pulled], s, "| asleep %.2f s after the last pull | landed %.1f out on average (max %.1f), %d over 30 out, %d ended off the floor" % [
			t, float(s.land_out_mean), out_max, flew, high])
		# --- open (each book where it lies) ---
		_trk.begin()
		var opened := 0
		for id: String in ids:
			var n = Interact.find(id)
			if n == null or not is_instance_valid(n.book):
				continue
			_trk.add_actor(n.book)
			if Interact.server_try(p.trooper, id, "open"):
				opened += 1
			await dev.wait(0.5)
		t = await _settle(12.0)
		s = _trk.stats()
		s["opened"] = opened
		s["sleep_s"] = _r(t)
		res[room + "_open"] = s
		_log_stats("books %s OPEN x%d" % [room, opened], s, "| asleep %.2f s after the last one" % t)
		# --- close ---
		_trk.begin()
		var closed := 0
		for id: String in ids:
			var n = Interact.find(id)
			if n == null or not is_instance_valid(n.book):
				continue
			_trk.add_actor(n.book)
			if Interact.server_try(p.trooper, id, "close"):
				closed += 1
			await dev.wait(0.25)
		t = await _settle(12.0)
		s = _trk.stats()
		s["closed"] = closed
		s["sleep_s"] = _r(t)
		res[room + "_close"] = s
		_log_stats("books %s CLOSE x%d" % [room, closed], s, "| asleep %.2f s after the last one" % t)
	_trk.on = false


# --- weapons: bullets, melee and blasts on props (impulses as the weapons give them, no damage) -----------------------

func _samples(room: String) -> Dictionary:
	# lightest, median and heaviest free props standing in a room (no books in shelves)
	var list: Array = []
	for b: PhysicsProp in _props_in(room):
		if not b.freeze and not (b is BookProp):
			list.append(b)
	list.sort_custom(func(a: PhysicsProp, b2: PhysicsProp) -> bool: return a.mass < b2.mass)
	if list.is_empty():
		return {}
	return {"light": list[0], "medium": list[list.size() / 2], "heavy": list[list.size() - 1]}


func _hit_test(tag: String, b: PhysicsProp, impulse: Vector3, times: int, gap_s: float) -> Dictionary:
	if not is_instance_valid(b):
		return {}
	_trk.begin([b])
	var from := b.global_position
	var mass := b.mass
	var lab := _label(b)
	for i in times:
		if is_instance_valid(b):
			b.hit(0.0, impulse, b.global_transform * b.center_of_mass, -1)
		await dev.wait(gap_s)
	var t := await _settle(10.0)
	var s := _trk.stats()
	s["sleep_s"] = _r(t)
	s["target"] = lab
	s["mass"] = _r(mass, 0.001)
	s["moved"] = _r(b.global_position.distance_to(from)) if is_instance_valid(b) else -1.0
	_log_stats("%s on %s (%.3f kg)" % [tag, lab, mass], s, "| it ended %.1f away, asleep after %.2f s" % [float(s.moved), t])
	return s


func _blast_test(tag: String, at: Vector3, radius: float) -> Dictionary:
	_trk.begin()
	await _ticks(2)
	Combat.explode(m, at, radius, 0.0, -1, 10.0, 1.0, -1.0, false)
	var t := await _settle(15.0)
	var s := _trk.stats()
	s["sleep_s"] = _r(t)
	s["at"] = _v(at)
	s["radius"] = radius
	_log_stats("%s r=%.1f at %s" % [tag, radius, str(_v(at))], s, "| asleep after %.2f s" % t)
	return s


func _pile_centre(room: String, types: Array) -> Vector3:
	# centre of the first pile of one of these types in a room (castle, brick_tower, can_stack...)
	var sum := Vector3.ZERO
	var n := 0
	var want := ""
	for b: PhysicsProp in _props_in(room):
		var par := b.get_parent()
		var t := str(par.get_meta("prop_type", "")) if par != null else ""
		if t in types and (want == "" or want == t):
			want = t
			sum += b.global_position
			n += 1
	return sum / float(n) if n > 0 else Vector3.INF


func _s_weapons() -> void:
	var res := _sec("weapons")
	_teleport(p.trooper, (h.marker("hallway.start") as Transform3D).origin + Vector3.UP * 0.3)
	await dev.wait(0.3)
	var smp := {"light": _first_of("bedroom", ["crayon"]), "medium": _first_of("bedroom", ["castle.part:wood"]), "heavy": _first_of("bedroom", ["trophy"])}
	for key: String in smp:
		if smp[key] == null or not is_instance_valid(smp[key]):
			continue
		var b: PhysicsProp = smp[key]
		res["rifle_" + key] = await _hit_test("rifle burst x10 (1.2 kg.u/s each)", b, Vector3(1, 0, 0) * 1.2, 10, 0.1)
		if is_instance_valid(smp[key]):
			res["punch_" + key] = await _hit_test("teddy punch (28 kg.u/s)", b, (Vector3(1, 0, 0) + Vector3.UP * 0.3).normalized() * 28.0, 1, 0.1)
		if is_instance_valid(smp[key]):
			res["roar_" + key] = await _hit_test("dino roar (60 kg.u/s)", b, (Vector3(0, 0, 1) + Vector3.UP * 0.6).normalized() * 60.0, 1, 0.1)
	var c := _pile_centre("bedroom", ["castle"])
	if c != Vector3.INF:
		res["grenade_castle"] = await _blast_test("grenade in the block castle", Vector3(c.x, _floor_y(c) + 1.0, c.z), 5.5)
	var c2 := _pile_centre("living_room", ["brick_tower", "game_stack"])
	if c2 != Vector3.INF:
		res["shell_living"] = await _blast_test("tank shell in a living-room pile", Vector3(c2.x, _floor_y(c2) + 1.0, c2.z), 6.5)
	var c3 := _pile_centre("kitchen", ["can_stack", "cereal_stack", "fruit_bowl"])
	if c3 != Vector3.INF:
		res["bomb_kitchen"] = await _blast_test("plane bomb on a kitchen pile", c3 + Vector3.UP * 0.5, 7.0)
	var c4 := _pile_centre("bathroom", ["tp_stack"])
	if c4 != Vector3.INF:
		res["grenade_bathroom"] = await _blast_test("grenade on the toilet-roll pyramid", c4 + Vector3.UP * 0.5, 5.5)
	# a blast right in front of a bookshelf (books still on it, or the pile of pulled ones)
	var shelf_book: BookProp = null
	for b: PhysicsProp in _props_in("bedroom"):
		if b is BookProp:
			shelf_book = b
			break
	if shelf_book != null:
		res["shell_books"] = await _blast_test("tank shell among the bedroom books", shelf_book.global_position + Vector3.UP * 1.0, 6.5)
	_trk.on = false


# --- push: pawns walking / driving into props ----------------------------------------------------------------------

func _drive_at(tag: String, pw: Pawn, target: PhysicsProp, secs: float, dist: float) -> Dictionary:
	if not is_instance_valid(target) or not is_instance_valid(pw):
		return {}
	var tp := target.global_position
	var fy := _floor_y(tp, [target.get_rid()])
	# how wide the target is (so the pawn starts outside it), and how wide the pawn
	var rad := 0.0
	for q3 in _live_tris(target):
		rad = maxf(rad, Vector2(q3.x - tp.x, q3.z - tp.z).length())
	dist += rad + 3.0
	# come from a side with free floor: try the four directions, keep the first whose start has floor at that level
	var dir := Vector3(1, 0, 0)
	for d: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var st := tp + d * dist
		var q := PhysicsRayQueryParameters3D.create(Vector3(st.x, fy + 3.0, st.z), Vector3(tp.x, fy + 3.0, tp.z) + d * (rad + 0.5), Layers.WORLD)
		if absf(_floor_y(Vector3(st.x, fy + 2.0, st.z)) - fy) < 0.6 and m.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			dir = d
			break
	var start := Vector3(tp.x, fy + 0.3, tp.z) + dir * dist
	_teleport(pw, start)
	var yaw := Pawn.yaw_of(-dir)
	pw.rotation.y = yaw
	rc.set_aim(yaw, 0.0)
	await dev.wait(0.4)
	_trk.begin([target])
	var from := target.global_position
	var mass := target.mass
	var lab := _label(target)
	rc.state.move = Vector2(0, 1)
	rc.state.sprint = true
	await dev.wait(secs)
	rc.state.move = Vector2.ZERO
	rc.state.sprint = false
	var t := await _settle(6.0)
	var s := _trk.stats()
	s["sleep_s"] = _r(t)
	s["target"] = lab
	s["mass"] = _r(mass, 0.001)
	s["pawn"] = pw.kind
	s["target_vmax"] = s.ac_vmax
	s["pawn_mass"] = pw.body_mass
	s["moved"] = _r(target.global_position.distance_to(from)) if is_instance_valid(target) else -1.0
	dev.log_line("PS %s: %s (%.2f kg) into %s (%.3f kg): it moved %.1f (peak %.1f u/s), asleep after %.2f s | others: vmax %.1f (%s), moved>1: %d, far>20: %d" % [
		tag, pw.kind, pw.body_mass, lab, mass, float(s.moved), float(s.ac_vmax), t, float(s.by_vmax), str(s.by_vmax_who), int(s.by_moved), int(s.by_far)])
	return s


func _spawn_toy(kind: String, at: Vector3) -> Pawn:
	var toy := ToyRegistry.create(kind)
	if toy == null:
		return null
	toy.net_id = m._alloc_net_id()
	toy.spawner = null
	m.pawns_root.add_child(toy)
	toy.global_position = at
	toy.reset_physics_interpolation()
	return toy


func _first_of(room: String, labels: Array) -> PhysicsProp:
	for exact: bool in [true, false]:   # "crayon" is the crayon, not the crayon_box
		for b: PhysicsProp in _props_in(room):
			var lab := _label(b)
			for want: String in labels:
				if lab == want or (not exact and lab.begins_with(want)):
					return b
	return null


## First live prop standing on a room floor whose label starts with one of these (any room).
func _first_floor(labels: Array) -> PhysicsProp:
	for exact: bool in [true, false]:
		for b: PhysicsProp in _props_in(""):
			if b.freeze or b.global_position.y > 1.6:
				continue
			var lab := _label(b)
			for want: String in labels:
				if lab == want or (not exact and lab.begins_with(want)):
					return b
	return null


func _s_push() -> void:
	var res := _sec("push")
	# things standing on a floor, from a beach ball to the toy chest; every pawn weight class runs into each
	var wants := ["ball", "crayon", "can", "brick", "block", "castle.part:wood", "game_stack.part", "chair", "kchair", "trash_bin", "toy_chest"]
	var worst := 0.0
	var worst_who := ""
	for kind: String in ["trooper", "teddy", "racer", "tank"]:
		var pw: Pawn = p.trooper
		if kind != "trooper":
			pw = _spawn_toy(kind, (h.marker("hallway.start") as Transform3D).origin + Vector3.UP * 0.5)
			if pw == null:
				continue
			await dev.wait(0.3)
			m.possess(p, p.trooper, pw)
			await dev.wait(0.3)
		for want: String in wants:
			if not is_instance_valid(pw):
				break
			var tgt := _first_floor([want])
			if tgt == null:
				continue
			var r: Dictionary = await _drive_at("push", pw, tgt, 1.8, 6.0 if kind == "trooper" else 12.0)
			if r.is_empty():
				continue
			res["%s_%s" % [kind, want]] = r
			if float(r.ac_vmax) > worst:
				worst = float(r.ac_vmax)
				worst_who = "%s into %s" % [kind, str(r.target)]
			worst = maxf(worst, float(r.by_vmax))
		if kind != "trooper":
			if is_instance_valid(pw):
				m.eject(pw)
			await dev.wait(0.3)
			if is_instance_valid(pw):
				pw.queue_free()
			await dev.wait(0.2)
	res["worst_speed"] = _r(worst)
	dev.log_line("PS push TOTAL: fastest any prop went: %.1f u/s (%s)" % [worst, worst_who])
	_trk.on = false


# --- stand: drop every toy kind on a sample of every prop type --------------------------------------------------------

## World-space triangles of what is drawn for a live prop (its visible meshes, the open book rig included).
func _live_tris(b: Node3D) -> PackedVector3Array:
	var tris := PackedVector3Array()
	for mi: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var xf := mi.global_transform
		for q in mi.mesh.get_faces():
			tris.append(xf * q)
	return tris


## Highest visible surface at (x, z): top y of the triangles above that point, or -INF.
func _top_at(tris: PackedVector3Array, x: float, z: float) -> float:
	var best := -INF
	var i := 0
	var n := tris.size()
	while i + 2 < n:
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		i += 3
		if (x < a.x and x < b.x and x < c.x) or (x > a.x and x > b.x and x > c.x) or (z < a.z and z < b.z and z < c.z) or (z > a.z and z > b.z and z > c.z):
			continue
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1.0e-9:
			continue
		var u := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
		var w := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
		var t := 1.0 - u - w
		if u < 0.0 or w < 0.0 or t < 0.0:
			continue
		var y := u * a.y + w * b.y + t * c.y
		if y > best:
			best = y
	return best


## How far below a pawn's origin the bottom of its collider is (negative = the collider starts above it: the
## racer rides 0.7 above its origin). "Feet" = origin + this.
func _foot_off(pw: Node3D) -> float:
	var low := INF
	for c in pw.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape != null:
			low = minf(low, ((c as CollisionShape3D).transform * _shape_aabb((c as CollisionShape3D).shape)).position.y)
	return low if low != INF else 0.0


## First triangle hit by a ray (from, unit dir): distance, or INF.
func _ray_tris(tris: PackedVector3Array, from: Vector3, dir: Vector3) -> float:
	var best := INF
	var i := 0
	var n := tris.size()
	while i + 2 < n:
		var a := tris[i]
		var e1 := tris[i + 1] - a
		var e2 := tris[i + 2] - a
		i += 3
		var pv := dir.cross(e2)
		var det := e1.dot(pv)
		if absf(det) < 1.0e-9:
			continue
		var tv := from - a
		var u := tv.dot(pv) / det
		if u < 0.0 or u > 1.0:
			continue
		var qv := tv.cross(e1)
		var v := dir.dot(qv) / det
		if v < 0.0 or u + v > 1.0:
			continue
		var t := e2.dot(qv) / det
		if t > 0.0 and t < best:
			best = t
	return best


## Targets: one live PhysicsProp per type (books: one on the floor closed, one laid open), plus two points on
## one sample of every static furniture type.
func _stand_targets() -> Array:
	var targets: Array = []
	var seen := {}
	for b: PhysicsProp in _props_in(""):
		var lab := _label(b)
		if b is BookProp:
			var bi := b.get_node_or_null("BookInteract")
			var st: Dictionary = bi.state if bi != null else {}
			if bool(st.get("open", false)):
				lab += "[laid open]"
			elif bool(st.get("pulled", false)) or bi == null:
				lab += "[lying]"
			else:
				continue   # still in its shelf: nothing to stand on
		if seen.has(lab):
			continue
		seen[lab] = true
		targets.append({"label": lab, "prop": b, "static": false})
	for smp: Dictionary in _static_samples:
		var root: Node3D = h.rooms_loaded.get(smp.room)
		if root == null:
			continue
		var props := root.get_node_or_null("Props")
		if props == null:
			continue
		var live: Array = []
		for c in props.get_children():
			if c.has_meta("prop_type"):
				live.append(c)
		if int(smp.index) >= live.size() or str((live[int(smp.index)] as Node).get_meta("prop_type")) != str(smp.type):
			continue
		var node: Node3D = live[int(smp.index)]
		var gx := node.global_transform
		var wt := PackedVector3Array()
		for q in (smp.tris as PackedVector3Array):
			wt.append(gx * q)
		var col: AABB = smp.col
		var cc := col.get_center()
		for off: Vector3 in [Vector3.ZERO, Vector3(col.size.x * 0.3, 0, col.size.z * 0.25), Vector3(-col.size.x * 0.28, 0, -col.size.z * 0.3)]:
			var wp := gx * (cc + off)
			targets.append({"label": "%s@%d" % [str(smp.type), targets.size()], "type": str(smp.type), "static": true, "tris": wt, "x": wp.x, "z": wp.z})
	return targets


func _s_stand() -> void:
	var res := _sec("stand")
	_teleport(p.trooper, (h.marker("hallway.start") as Transform3D).origin + Vector3.UP * 0.3)
	# make sure there is a laid-open book and a closed one lying about (the books section leaves them closed)
	for room: String in ["bedroom", "living_room"]:
		var ids := _book_ids(room)
		var opened := 0
		var k := 0
		for id: String in ids:
			var st := Interact.get_state(id)
			if bool(st.get("pulled", false)):
				k += 1
				if k % 2 == 0 and opened < 2 and Interact.server_try(p.trooper, id, "open"):
					opened += 1
		if ids.size() > 0 and k == 0:
			Interact.server_try(p.trooper, ids[0], "pull")
			if ids.size() > 1:
				Interact.server_try(p.trooper, ids[1], "pull")
	await dev.wait(3.0)
	for room: String in ["bedroom", "living_room"]:
		var ids := _book_ids(room)
		var have_open := false
		for id: String in ids:
			if bool(Interact.get_state(id).get("open", false)):
				have_open = true
		if not have_open:
			for id: String in ids:
				if bool(Interact.get_state(id).get("pulled", false)) and Interact.server_try(p.trooper, id, "open"):
					break
	await dev.wait(2.0)
	var targets := _stand_targets()
	var kinds: Array = ["trooper"]
	kinds.append_array(ToyRegistry.available())
	var pawns := {}
	var park := (h.marker("hallway.start") as Transform3D).origin
	for kind: String in kinds:
		var pw: Pawn = p.trooper if kind == "trooper" else _spawn_toy(kind, park + Vector3(cos(pawns.size() * 0.55) * 9.0, 0.6, sin(pawns.size() * 0.55) * 9.0))
		if pw != null:
			pawns[kind] = pw
			pw.invulnerable_time = 99999.0
	await dev.wait(0.5)
	var n := targets.size()
	var tally := {}     # kind -> {on_top, inside, floating, off}
	var by_target := {}  # label -> {on_top, inside, floating, off}
	var inside_list: Array = []
	var inside_feet := 0     # the same test from the bottom of the pawn's collider (the racer rides 0.7 above its origin)
	var floating_feet := 0
	var inside_feet_by := {}
	var foot := {}
	for kind: String in pawns:
		foot[kind] = _foot_off(pawns[kind])
	var kicked := 0      # dynamic props that left at speed when a toy landed on them
	var kick_max := 0.0
	dev.log_line("PS stand: %d targets x %d pawn kinds" % [n, pawns.size()])
	for r in n:
		var jobs: Array = []
		var ki := 0
		for kind: String in pawns:
			var tg: Dictionary = targets[(r + ki) % n]
			ki += 1
			if not is_instance_valid(pawns[kind]):
				continue
			var pw: Pawn = pawns[kind]
			if not pw.alive or not pw.is_inside_tree():
				continue
			var x := 0.0
			var z := 0.0
			var tris: PackedVector3Array
			if bool(tg["static"]):
				x = float(tg.x)
				z = float(tg.z)
				tris = tg.tris
			else:
				if not is_instance_valid(tg.prop):
					continue
				var b: PhysicsProp = tg.prop
				if b.broken or not b.is_inside_tree():
					continue
				var cw := b.global_transform * b.center_of_mass
				x = cw.x
				z = cw.z
				tris = _live_tris(b)
			var top := _top_at(tris, x, z)
			if top == -INF:
				continue
			_teleport(pw, Vector3(x, top + 1.6, z))
			jobs.append({"kind": kind, "pw": pw, "tg": tg, "x": x, "z": z, "prop_from": (tg.prop as Node3D).global_position if not bool(tg["static"]) and is_instance_valid(tg.prop) else Vector3.ZERO, "vmax": 0.0})
		for i in 84:   # 1.4 s
			await get_tree().physics_frame
			for j: Dictionary in jobs:
				if not bool(j.tg["static"]) and is_instance_valid(j.tg.prop):
					j["vmax"] = maxf(float(j["vmax"]), (j.tg.prop as RigidBody3D).linear_velocity.length())
		for j: Dictionary in jobs:
			if not is_instance_valid(j.pw):
				continue
			var pw: Pawn = j.pw
			var tg: Dictionary = j.tg
			var feet := pw.global_position
			var tris: PackedVector3Array
			if bool(tg["static"]):
				tris = tg.tris
			elif is_instance_valid(tg.prop):
				tris = _live_tris(tg.prop)
			var top := _top_at(tris, feet.x, feet.z)
			var verdict := "off"
			if top != -INF:
				if feet.y < top - 0.8:
					verdict = "inside"
				elif feet.y > top + 0.8:
					verdict = "floating"
				else:
					verdict = "on_top"
			if verdict == "inside":
				inside_list.append({"pawn": j.kind, "target": tg.label, "sunk": _r(top - feet.y), "feet": _v(feet)})
			if top != -INF:
				var fy := feet.y + float(foot.get(j.kind, 0.0))
				if fy < top - 0.8:
					inside_feet += 1
					var tk := str(tg.get("type", tg.label))
					inside_feet_by[tk] = int(inside_feet_by.get(tk, 0)) + 1
				elif fy > top + 0.8:
					floating_feet += 1
			if not tally.has(j.kind):
				tally[j.kind] = {"on_top": 0, "inside": 0, "floating": 0, "off": 0}
			tally[j.kind][verdict] = int(tally[j.kind][verdict]) + 1
			var tl := str(tg.get("type", tg.label))
			if not by_target.has(tl):
				by_target[tl] = {"on_top": 0, "inside": 0, "floating": 0, "off": 0, "prop_vmax": 0.0}
			by_target[tl][verdict] = int(by_target[tl][verdict]) + 1
			if not bool(tg["static"]):
				by_target[tl]["prop_vmax"] = maxf(float(by_target[tl]["prop_vmax"]), float(j.vmax))
				kick_max = maxf(kick_max, float(j.vmax))
				if float(j.vmax) > 20.0:
					kicked += 1
	var tot := {"on_top": 0, "inside": 0, "floating": 0, "off": 0}
	for kind: String in tally:
		for k: String in tot:
			tot[k] = int(tot[k]) + int(tally[kind][k])
		dev.log_line("PS stand %-8s on top %3d  inside %3d  floating %3d  off %3d" % [kind, int(tally[kind].on_top), int(tally[kind].inside), int(tally[kind].floating), int(tally[kind].off)])
	var bad_targets: Array = []
	for tl: String in by_target:
		if int(by_target[tl].inside) > 0 or int(by_target[tl].floating) > 0:
			bad_targets.append(tl)
			dev.log_line("PS stand target %-26s on top %2d  INSIDE %2d  FLOATING %2d  off %2d" % [tl, int(by_target[tl].on_top), int(by_target[tl].inside), int(by_target[tl].floating), int(by_target[tl].off)])
	res["targets"] = n
	res["inside_from_collider_bottom"] = inside_feet
	res["floating_from_collider_bottom"] = floating_feet
	res["inside_from_collider_bottom_by_target"] = inside_feet_by
	dev.log_line("PS stand, measured from the bottom of each pawn's collider: inside %d, floating %d | inside by target %s" % [inside_feet, floating_feet, str(inside_feet_by)])
	res["totals"] = tot
	res["by_kind"] = tally
	res["by_target"] = by_target
	res["inside"] = inside_list.slice(0, 200)
	res["targets_with_inside_or_floating"] = bad_targets
	res["props_kicked_over_20"] = kicked
	res["prop_kick_vmax"] = _r(kick_max)
	dev.log_line("PS stand TOTAL: on top %d, inside %d, floating %d, off %d | target types with a toy inside / floating: %d of %d | props that shot away (>20 u/s) under a landing toy: %d (peak %.1f u/s)" % [
		int(tot.on_top), int(tot.inside), int(tot.floating), int(tot.off), bad_targets.size(), by_target.size(), kicked, kick_max])
	for kind: String in pawns:
		if kind != "trooper" and is_instance_valid(pawns[kind]):
			(pawns[kind] as Node).queue_free()
	_teleport(p.trooper, park + Vector3.UP * 0.3)
	await dev.wait(0.5)


# --- walk: the soldier walks into a sample of every prop type -----------------------------------------------------------

func _s_walk() -> void:
	var res := _sec("walk")
	var seen := {}
	var tally := {"blocked": 0, "on_top": 0, "inside": 0, "pushed": 0, "na": 0}
	var inside_list: Array = []
	var pushed_list: Array = []
	var through: Array = []   # the soldier ended past the first visible surface on his way in (by more than 0.8)
	var pw: Pawn = p.trooper
	for cand in _props_in(""):
		if not is_instance_valid(cand) or (cand as PhysicsProp).broken or not (cand as Node).is_inside_tree():
			continue
		var b: PhysicsProp = cand
		var lab := _label(b)
		if b is BookProp:
			var bi := b.get_node_or_null("BookInteract")
			var st: Dictionary = bi.state if bi != null else {}
			if bool(st.get("open", false)):
				lab += "[laid open]"
			elif bool(st.get("pulled", false)) or bi == null:
				lab += "[lying]"
		if seen.has(lab):
			continue
		seen[lab] = true
		var c := b.global_transform * b.center_of_mass
		var tris := _live_tris(b)
		var low := INF
		var rad := 0.0
		var k := 0
		while k < tris.size():
			low = minf(low, tris[k].y)
			rad = maxf(rad, Vector2(tris[k].x - c.x, tris[k].z - c.z).length())
			k += 1
		if low == INF:
			continue
		# from the side with free floor at the prop's base
		var dir := Vector3.ZERO
		for d: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
			var st2 := Vector3(c.x, low + 1.5, c.z) + d * (rad + 3.0)
			var fy := _floor_y(st2)
			var q := PhysicsRayQueryParameters3D.create(Vector3(st2.x, low + 1.0, st2.z), Vector3(c.x, low + 1.0, c.z) + d * (rad + 0.2), Layers.WORLD)
			if absf(fy - low) < 0.5 and m.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				dir = d
				break
		if dir == Vector3.ZERO:
			tally["na"] = int(tally["na"]) + 1
			continue
		var start := Vector3(c.x, low + 0.25, c.z) + dir * (rad + 3.0)
		_teleport(pw, start)
		var yaw := Pawn.yaw_of(-dir)
		rc.set_aim(yaw, 0.0)
		await _ticks(12)
		var from := b.global_position
		rc.state.move = Vector2(0, 1)
		var vmax := 0.0
		for i in 80:
			await get_tree().physics_frame
			if is_instance_valid(cand):
				vmax = maxf(vmax, (cand as RigidBody3D).linear_velocity.length())
		rc.state.move = Vector2.ZERO
		await _ticks(6)
		if not is_instance_valid(cand):
			continue
		var feet := pw.global_position
		var now_tris := _live_tris(b)
		var top := _top_at(now_tris, feet.x, feet.z)
		var moved := b.global_position.distance_to(from)
		# how far in: the first visible surface on a line from where he started, at knee height, against how far he got
		var surf := _ray_tris(now_tris, start + Vector3.UP * 0.6, -dir)
		var went := (start - feet).dot(dir)
		var aside := ((start - feet) - dir * went).length()   # (he slid round it: not "into it")
		if surf != INF and went > surf + 0.8 and aside < 0.5:
			through.append({"target": lab, "past_surface": _r(went - surf), "mass": _r(b.mass, 0.001)})
		var verdict := "blocked"
		if top != -INF and feet.y < top - 0.8 and feet.y > low - 0.3:
			verdict = "inside"
			inside_list.append({"target": lab, "sunk": _r(top - feet.y), "mass": _r(b.mass, 0.001)})
		elif top != -INF and feet.y >= top - 0.8:
			verdict = "on_top"
		elif moved > 1.0:
			verdict = "pushed"
			pushed_list.append({"target": lab, "moved": _r(moved), "vmax": _r(vmax), "mass": _r(b.mass, 0.001)})
		tally[verdict] = int(tally[verdict]) + 1
	rc.state.move = Vector2.ZERO
	res["totals"] = tally
	res["inside"] = inside_list
	res["pushed"] = pushed_list
	res["through_surface"] = through
	dev.log_line("PS walk: ended past the first visible surface (walked into it): %d %s" % [through.size(), str(through)])
	dev.log_line("PS walk (soldier into %d prop types): blocked %d, stepped on top %d, INSIDE %d, pushed away %d, not reachable on foot %d" % [seen.size(), int(tally.blocked), int(tally.on_top),
		int(tally.inside), int(tally.pushed), int(tally.na)])
	for e: Dictionary in inside_list:
		dev.log_line("PS   walk inside: %s (sunk %.1f)" % [str(e.target), float(e.sunk)])
	for e: Dictionary in pushed_list:
		dev.log_line("PS   walk pushed: %s %.3f kg moved %.1f at up to %.1f u/s" % [str(e.target), float(e.mass), float(e.moved), float(e.vmax)])


# --- stream: a messy room leaves memory and comes back ------------------------------------------------------------------

func _s_stream() -> void:
	var res := _sec("stream")
	var room := "bedroom"
	_teleport(p.trooper, (h.marker("living_room.start") as Transform3D).origin + Vector3.UP * 0.3 if h.marker_names("living_room").has("living_room.start") else (h.marker("hallway.start") as Transform3D).origin + Vector3.UP * 0.3)
	await dev.wait(0.5)
	_trk.on = false
	# where everything lies now (room-local), by prop id
	var root: Node3D = h.rooms_loaded.get(room)
	if root == null:
		dev.log_line("PS stream: %s is not loaded" % room)
		return
	var inv := root.global_transform.affine_inverse()
	var before := {}
	var labels := {}
	for b in (h._phys.get(room, []) as Array):
		if is_instance_valid(b) and not (b as PhysicsProp).broken:
			before[(b as PhysicsProp).prop_id] = inv * (b as Node3D).global_transform
			labels[(b as PhysicsProp).prop_id] = _label(b)
	var awake_before := 0
	for b: PhysicsProp in _props_in(room):
		if not b.sleeping and not b.freeze:
			awake_before += 1
	# let it go: unpin, wait until the house frees it
	h.release_room(room)
	var t := 0.0
	while h.is_loaded(room) and t < 20.0:
		await dev.wait(0.25)
		t += 0.25
	var unloaded: bool = not h.is_loaded(room)
	dev.log_line("PS stream: %s %s after %.1f s (%d props recorded, %d were awake)" % [room, "left memory" if unloaded else "DID NOT UNLOAD", t, before.size(), awake_before])
	h.preload_room(room)
	t = 0.0
	while not h.is_loaded(room) and t < 60.0:
		await dev.wait(0.25)
		t += 0.25
	await dev.wait(0.5)
	root = h.rooms_loaded.get(room)
	if root == null:
		dev.log_line("PS stream: %s did not come back" % room)
		return
	inv = root.global_transform.affine_inverse()
	var jump_max := 0.0
	var jumped := 0
	var jump_who := ""
	var back := 0
	for b in (h._phys.get(room, []) as Array):
		if not is_instance_valid(b):
			continue
		var id: int = (b as PhysicsProp).prop_id
		if not before.has(id):
			continue
		back += 1
		var d := ((inv * (b as Node3D).global_transform).origin as Vector3).distance_to((before[id] as Transform3D).origin)
		if d > 0.5:
			jumped += 1
		if d > jump_max:
			jump_max = d
			jump_who = str(labels[id])
	var list := _props_in(room)
	var ov := _overlaps(list)
	_trk.begin()
	await _ticks(2)
	_wake(list)
	var ts := await _settle(10.0)
	var s := _trk.stats()
	s["unloaded"] = unloaded
	s["props_back"] = back
	s["moved_by_reload"] = jumped
	s["moved_by_reload_max"] = _r(jump_max)
	s["moved_by_reload_who"] = jump_who
	s["overlaps"] = ov.size()
	s["sleep_s"] = _r(ts)
	res[room] = s
	_log_stats("stream %s back in, all %d props woken" % [room, list.size()], s, "| %d of %d props not where they were left (max %.1f: %s) | overlapping on load: %d | asleep after %.2f s" % [
		jumped, back, jump_max, jump_who, ov.size(), ts])
	_trk.on = false


# --- restore: the saved object state applied again (what loading a save does to the books) --------------------------------

func _s_restore() -> void:
	var res := _sec("restore")
	var st := Interact.export_state()
	var where := {}
	for room: String in ["bedroom", "living_room"]:
		for id: String in _book_ids(room):
			var n = Interact.find(id)
			if n != null and is_instance_valid(n.book):
				where[id] = (n.book as Node3D).global_position
	_trk.begin()
	await _ticks(2)
	Interact.import_state(st)
	await _ticks(2)
	var jumped := 0
	var jump_max := 0.0
	for id: String in where:
		var n = Interact.find(id)
		if n == null or not is_instance_valid(n.book):
			continue
		var d := (n.book as Node3D).global_position.distance_to(where[id])
		if d > 0.5:
			jumped += 1
		jump_max = maxf(jump_max, d)
	var ov := _overlaps(_props_in("bedroom") + _props_in("living_room"))
	_wake(_props_in("bedroom") + _props_in("living_room"))
	var t := await _settle(10.0)
	var s := _trk.stats()
	s["books"] = where.size()
	s["books_moved_by_restore"] = jumped
	s["books_moved_by_restore_max"] = _r(jump_max)
	s["overlaps"] = ov.size()
	s["sleep_s"] = _r(t)
	res["books"] = s
	_log_stats("restore saved object state (%d books)" % where.size(), s, "| %d books put somewhere else than where they lay (max %.1f) | overlapping after restore: %d | asleep after %.2f s" % [
		jumped, jump_max, ov.size(), t])
	_trk.on = false
