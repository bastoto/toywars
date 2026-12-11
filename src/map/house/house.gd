class_name House
extends Node3D
## The connected apartment at runtime (`match.house`; null on the single-room maps). Owns the room layout
## (Apartment), streams the rooms around the local player, blends the lighting between them (HouseLight),
## keeps the navigation of every visited room, and answers the story lane's questions (House API,
## docs/STORY_CONTRACTS.md §2). See docs/HOUSE.md.
##
## Streaming: the room the player is in stays loaded with its neighbours; from the hub (the hallway) a room
## loads when the player comes within LOAD_NEAR of its door and is freed past UNLOAD_FAR. Rooms build over
## several frames (BUILD_SLICE_MS of work per frame), hidden behind their doorway: until both sides of a
## door are loaded a dark veil and an invisible gate fill the opening, and the veil only lifts while it is
## off screen (or the player is right at it). Unloaded rooms remember their physics props (transform, or
## gone) and their toys; interactables persist in the Interact registry.

signal room_entered(participant, room_id: String)
signal room_loaded(room_id: String)
signal room_unloaded(room_id: String)

const LOAD_NEAR := 96.0        ## hub: load a room when the player is this close to its door (prefetch: early)
const UNLOAD_FAR := 120.0      ## hub: free it again past this distance (hysteresis)
const HYSTERESIS := 30.0       ## a held neighbour gives way when another door is this much closer...
const HOLD_NEAR := 36.0        ## ...and never while its own door is this close
const AHEAD_BONUS := 30.0      ## a door ahead of the player counts this much closer
const MIN_DWELL := 10.0        ## a streamed-in neighbour stays at least this long (s): no load / free ping-pong
const SWITCH_NEAR := 60.0      ## hub: a held neighbour is swapped for another only once that door is this close
const SHUT_NEAR := 28.0        ## a room behind a shut door (crawl gap) is only wanted this close to the gap (3D)
const SHUT_APPROACH := 64.0    ## ...or this close when walking at it along the floor (a build takes 2-4 s)
const LOCKED_NEAR := 20.0      ## ...and behind a shut, locked one only right at the gap
## Stopping a worker build: it only checks its cancel flag between pieces (a shell merge or a big prop takes
## seconds on a saturated machine). Waiting pumps the RenderingServer, so it always progresses; a build
## left running while the engine tears down crashed a release build (heap corruption) once at 2 fps.
const STOP_WAIT_MS := 20000
## Toy rigs baked ahead on a worker while their room streams in (RigSkin.prewarm): measured worse on Low
## (the offline toy build on the main thread took up to 1.2 s under load, the frames around it 0.9-1.6 s,
## against 0.4-0.6 s for the bake at spawn), so it is off; --house_rig_prewarm turns it on to measure.
var PREWARM_RIGS := "--house_rig_prewarm" in OS.get_cmdline_user_args()
const MAX_ROOMS := 2           ## rooms in memory at once (pins excepted): what fits the budgets
const THREADED := true         ## streamed rooms build their static part on a worker thread (--house_nothread: off)
const BUILD_SLICE_MS := 6.0    ## streaming: build work per frame before yielding
const MAX_PROBES := 3          ## reflection probes on at once (the project has 4 atlas slots)
const REVEAL_NEAR := 22.0      ## a veil lifts even on screen when the player is this close to it
const LIGHT_MASK_EXTRA := 1 | (0xFF << 10)   ## room lights also light pawns (layer 1, hidden-self and viewmodel layers)

var map := {}
var recs := {}                 ## id -> {id, index, map, room, size, xform, bit}
var doors: Array = []          ## Apartment.doors()
var rooms_loaded := {}         ## id -> room root (fully built)
var light: HouseLight
var focus := Vector3.ZERO      ## streaming focus: the local player
var stats := {}                ## id -> {ms, frames, slice_max_ms, loads}
var events: Array[String] = [] ## streaming log (scenarios print it)
var auto_stream := true        ## tests can freeze streaming

var _queue: Array[String] = []
var _building := ""
var _pins := {}
var _phys := {}                ## id -> Array[PhysicsProp] of the loaded room, in build order
var _props_saved := {}         ## id -> Array: room-local Transform3D per prop, or null (broken / gone)
var _props_moving := {}        ## id -> {index: true}: props that were not at rest when the room left memory
var _props_total := {}         ## id -> how many props the room is built with (the size of its saved list)
var _spawners := {}            ## id -> Array of toy spawners {type, xform, toy, timer}
var _where := {}               ## participant id -> room id
var _gates: Array = []         ## per door: {body, cs, veil, closed}
var _nav := {}                 ## id -> NavigationRegion3D
var _building_root: Node3D = null   ## the root of the build in flight (cancel mark)
var _prewarm_queue: Array[String] = []   ## toy kinds whose rig geometry is baked ahead (RigSkin.prewarm)
var _loaded_at := {}           ## id -> _now() when it finished loading (MIN_DWELL)
var _unload_wait := {}         ## id -> seconds waited for its doors to leave the screen
var _freeze_t := 0.0
var _edge_margin_before := -1.0
var _vent_link: NavigationLink3D
var _rebake_serial := 0
var _pending_root: Node3D = null
var _task_sem: Semaphore = null
var _task_job: Dictionary = {}
var _in_passage := false
var _came_from := ""            ## the room the player was in before entering a passage
var _task := -1                ## worker-thread build in flight (WorkerThreadPool task id)
var _heading := Vector3.ZERO    ## smoothed walking direction of the player (streaming prefers doors ahead)
static var _nav_cache := {}    ## id -> NavigationMesh (baked once per session, kept while rooms unload)


## MapBuilder.build() hands the "apartment" map here. Builds the start room and what it needs at once (the
## match's loading card covers it) and returns the usual map info (spawns of the start room; toys and props
## are managed per room by the House).
static func create(m: Dictionary, parent: Node3D) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var h := House.new()
	h.name = "House"
	h.map = m
	parent.add_child(h)
	h._setup()
	var start := h.start_room()
	var spawns: Array = []
	var rec: Dictionary = h.recs[start]
	for s in (rec.map as Dictionary).get("spawns", []):
		spawns.append({"team": -1, "xform": (rec.xform as Transform3D) * MapBuilder._xform(s)})
	if spawns.is_empty():
		spawns.append({"team": -1, "xform": h.marker(start + ".spawn")})
	h.focus = (spawns[0].xform as Transform3D).origin
	h.light = HouseLight.new()
	h.add_child(h.light)
	h.light.setup(h, start)
	for id in h._desired():
		h._build(id, false)
	h._open_ready_gates(true)
	print("[house] apartment ready in %d ms: %s" % [(Time.get_ticks_usec() - t0) / 1000, ", ".join(h.rooms_loaded.keys())])
	Lighting.current = Lighting.mood_of(rec.room)
	return {"spawns": spawns, "toys": [], "flags": [], "hill": {}, "size": rec.size, "props": [], "house": h}


func _setup() -> void:
	recs = Apartment.rooms()
	doors = Apartment.doors(recs)
	# per-room time of day for this visit (config.house_times {room: time}), else config.time_of_day
	var times: Variant = Game.match_node.config.get("house_times", {}) if Game.match_node else {}
	if times is Dictionary:
		for id: String in times:
			if recs.has(id) and str(times[id]) in Lighting.TIMES:
				(recs[id].room as Dictionary)["time_of_day"] = str(times[id])
	_nav_cache.clear()   # door poses (story state) and room content may differ from the last match
	if Settings.quality == 0 and not "--no-trim" in OS.get_cmdline_user_args():
		# what the last scene (menu, previous chapter) left in the caches and nothing uses any more
		var tm := Mats.trim_unused()
		var tg := WorldBatch.trim_mesh_cache()
		print("[house] match start: trimmed %d unused materials, %d source meshes" % [tm, tg])
	for d: Dictionary in doors:
		if d.kind == "door":
			_gates.append(_make_gate(d, d.pos, [d.a, d.b]))
		else:
			# lock-step passage (cat flap, vent): its own dark tunnel and a veil at each end, closed while
			# the room on that side is not loaded (only one of the two rooms is in memory while crossing)
			_make_tunnel(d)
			_make_passage_object(d)
			var half := float(d.depth) * 0.5 - 0.3
			_gates.append(_make_gate(d, (d.pos as Vector3) - (d.normal as Vector3) * half, [d.a], 0.6))
			_gates.append(_make_gate(d, (d.pos as Vector3) + (d.normal as Vector3) * half, [d.b], 0.6))
	var nm := get_world_3d().navigation_map
	_edge_margin_before = NavigationServer3D.map_get_edge_connection_margin(nm)
	# rooms bake their own nav meshes; their edges meet in the middle of each 8-deep doorway, 1.5 apart
	# once eroded by the agent radius: a wider margin stitches them
	NavigationServer3D.map_set_edge_connection_margin(nm, 2.0)
	# the vent duct crosses the void between two rooms (no room's nav covers it): a link through it
	for d: Dictionary in doors:
		if d.kind == "vent":
			var link := NavigationLink3D.new()
			link.name = "NavLink_vent"
			link.bidirectional = true
			link.start_position = (d.pos as Vector3) - (d.normal as Vector3) * (float(d.depth) * 0.5 + 3.0)
			link.end_position = (d.pos as Vector3) + (d.normal as Vector3) * (float(d.depth) * 0.5 + 3.0)
			link.enabled = bool(Interact.get_state("bathroom.vent").get("open", false))   # only once the grille popped
			add_child(link)
			_vent_link = link
	# doors are objects: when one moves, the hallway's nav is baked again (a shut door blocks paths)
	if Interact.has_signal("state_changed"):
		Interact.state_changed.connect(_on_object_changed)
	# rooms come back as the player walks: their part meshes stay cached (shell rebuilds ~10x faster)
	# (not on Low: the cached part meshes cost ~10-15 MB of the tight Low VRAM budget)
	WorldBatch.keep_mesh_cache = Settings.quality >= 1 and not ("--house_trim" in OS.get_cmdline_user_args())
	# toy kinds stay baked for the match on High (a room loaded again re-baked its toys' rigs on the main
	# thread: 60-850 ms frames); Low keeps the release-on-last-instance rule and prewarms instead
	RigSkin.keep_cache = (Settings.quality >= 1 or "--house_rig_keep" in OS.get_cmdline_user_args()) and not ("--house_rig_release" in OS.get_cmdline_user_args())
	ContactShadows.slice_setup = true   # rooms stream in during play: contact maps bake one surface per frame
	_warm_for_threads()


func _on_object_changed(oid: String, s: Dictionary) -> void:
	if oid == "bathroom.vent" and _vent_link:
		_vent_link.enabled = bool(s.get("open", false))
		return
	if not oid.begins_with("hallway.door_"):
		return
	_nav_cache.erase(Apartment.HUB)
	# once the leaf has finished moving (debounced: several doors may change at once)
	_rebake_serial += 1
	var serial := _rebake_serial
	get_tree().create_timer(1.2).timeout.connect(func() -> void:
		if serial == _rebake_serial and is_inside_tree() and rooms_loaded.has(Apartment.HUB):
			_nav_for(Apartment.HUB, rooms_loaded[Apartment.HUB], true)
			events.append("%.2f nav hallway rebake (%s)" % [_now(), oid]))


func _exit_tree() -> void:
	# a room still building on a worker thread must stop before the session caches go (Settings._exit_tree)
	_stop_worker(STOP_WAIT_MS)
	RigSkin.wait_jobs(STOP_WAIT_MS)
	_prewarm_queue.clear()
	if RigSkin.keep_cache:
		RigSkin.keep_cache = false
		RigSkin.trim_unused()
	ContactShadows.slice_setup = false
	if Interact.has_signal("state_changed") and Interact.state_changed.is_connected(_on_object_changed):
		Interact.state_changed.disconnect(_on_object_changed)
	if WorldBatch.keep_mesh_cache:
		WorldBatch.keep_mesh_cache = false
		WorldBatch.trim_mesh_cache()
	if _edge_margin_before >= 0.0 and is_inside_tree():
		NavigationServer3D.map_set_edge_connection_margin(get_world_3d().navigation_map, _edge_margin_before)


## Time of day from now on (story: evening falls during a chapter, one room visited at night).
## room_id "" = the whole flat (the match's config.time_of_day; rooms with their own time keep it), else
## that room only. The shared sun, sky and grade ease to it right away; a loaded room's own lamps, fills and
## ambience bed follow when it is built again (its next visit). Times: Lighting.TIMES.
func set_time_of_day(t: String, room_id := "") -> void:
	if not t in Lighting.TIMES:
		push_warning("House.set_time_of_day: unknown time '%s' (%s)" % [t, Lighting.TIMES])
		return
	if room_id == "":
		if Game.match_node:
			Game.match_node.config["time_of_day"] = t
	elif recs.has(room_id):
		(recs[room_id].room as Dictionary)["time_of_day"] = t
	else:
		push_warning("House.set_time_of_day: unknown room '%s'" % room_id)
		return
	events.append("time %s %s" % [room_id if room_id != "" else "all", t])
	if light:
		light.refresh_moods()
	var here := room_of(view_position())
	if recs.has(here):
		Lighting.current = Lighting.mood_of(recs[here].room)


## One line for the dev heartbeat: the worker build in flight, what is building, what is loaded.
func debug_state() -> String:
	var running := _task >= 0 and not WorkerThreadPool.is_task_completed(_task)
	return "house task=%d%s building=%s loaded=%s" % [_task, " (running)" if running else "", _building if _building != "" else "-", ",".join(rooms_loaded.keys())]


## Time of day a room shows (its own, else the match's).
func time_of_day(room_id: String) -> String:
	return Lighting.time_of_day(recs[room_id].room) if recs.has(room_id) else Lighting.time_of_day({})


## The room the match starts in: config.house_start, else the map's start (the hallway).
func start_room() -> String:
	var s := str(map.get("start", Apartment.HUB))
	if Game.match_node != null:
		s = str(Game.match_node.config.get("house_start", s))
	return s if recs.has(s) else Apartment.HUB


# --- House API (docs/STORY_CONTRACTS.md §2) -------------------------------------------------------------

## Which room a position is in (the doorway's 8-deep opening belongs half to each side). Outside every
## room: the nearest one.
func room_of(pos: Vector3) -> String:
	var best := ""
	var best_d := INF
	for id: String in recs:
		var r := _local_rect(id)
		var lp: Vector3 = (recs[id].xform as Transform3D).affine_inverse() * pos
		var dx := maxf(absf(lp.x) - r.x, 0.0)
		var dz := maxf(absf(lp.z) - r.y, 0.0)
		var d := dx * dx + dz * dz
		if d <= 0.0:
			return id
		if d < best_d:
			best_d = d
			best = id
	return best


## Half extents of a room's floor rectangle, grown to the middle of its walls.
func _local_rect(id: String) -> Vector2:
	var s: Vector3 = recs[id].size
	return Vector2(s.x * 0.5 + MapBuilder.WALL_T, s.z * 0.5 + MapBuilder.WALL_T)


## The rooms connected to a room (by a door; later also the cat flap and the vent).
func neighbours(room_id: String) -> Array:
	var out: Array = []
	for d: Dictionary in doors:
		if d.a == room_id and not out.has(d.b):
			out.append(d.b)
		elif d.b == room_id and not out.has(d.a):
			out.append(d.a)
	return out


func is_loaded(room_id: String) -> bool:
	return rooms_loaded.has(room_id)


## A named marker `<room_id>.<name>` in world space (room.markers; Vector3 markers face the room's +z).
func marker(marker_name: String) -> Transform3D:
	var parts := marker_name.split(".", true, 1)
	if parts.size() == 2 and recs.has(parts[0]):
		var mk: Dictionary = recs[parts[0]].room.get("markers", {})
		if mk.has(parts[1]):
			var v: Variant = mk[parts[1]]
			var local := v as Transform3D if v is Transform3D else Transform3D(Basis.IDENTITY, MapBuilder.v3(v))
			return (recs[parts[0]].xform as Transform3D) * local
	push_warning("House.marker: unknown marker '%s'" % marker_name)
	return Transform3D.IDENTITY


## Every marker name of a room (or of the whole apartment with ""), for tools and tests.
func marker_names(room_id := "") -> Array:
	var out: Array = []
	for id: String in recs:
		if room_id == "" or id == room_id:
			for k in (recs[id].room.get("markers", {}) as Dictionary):
				out.append("%s.%s" % [id, k])
	return out


## Puts a pawn on a marker. Loads the marker's room (and what it needs) first, at once: used by save /
## load and chapter starts, behind a fade.
func teleport(pawn: Node3D, marker_name: String) -> void:
	var xf := marker(marker_name)
	var id := marker_name.get_slice(".", 0)
	focus = xf.origin
	# only the marker's own room is built at once, and only when it is not there yet (one blocking build:
	# behind the loading card or a fade). Its neighbour streams in afterwards (sliced / threaded), and
	# rooms already loaded stay unless the target room needs their place.
	if recs.has(id) and not rooms_loaded.has(id):
		if _building == id:
			_cancel_streamed_build()
		var keep := _desired()   # (focus is the marker now: the target room and its neighbour)
		for pass_ in 2:   # make room for the target: rooms the new spot does not want go first
			for old: String in rooms_loaded.keys():
				if rooms_loaded.size() < MAX_ROOMS:
					break
				if _pins.has(old) or (pass_ == 0 and keep.has(old)):
					continue
				_unload(old)
		events.append("%.2f teleport %s: blocking build of %s" % [_now(), marker_name, id])
		print("[house] teleport to %s: %s is not loaded, blocking build (hide it behind a fade, or use teleport_async)" % [marker_name, id])
		_build(id, false)
	_open_ready_gates(true)
	_place(pawn, xf)


## Teleport without a blocking build (gameplay: checkpoints, set pieces that cannot hide behind a fade):
## the pawn waits where it is (frozen) while the marker's room streams in on the worker, then moves.
func teleport_async(pawn: Node3D, marker_name: String) -> void:
	var xf := marker(marker_name)
	var id := marker_name.get_slice(".", 0)
	if recs.has(id) and not rooms_loaded.has(id):
		preload_room(id)
		_queue.erase(id)
		_queue.push_front(id)
		var t := 0.0
		while not rooms_loaded.has(id) and t < 20.0 and is_inside_tree():
			if pawn != null and is_instance_valid(pawn) and pawn is CharacterBody3D:
				(pawn as CharacterBody3D).velocity = Vector3.ZERO
			await get_tree().process_frame
			t += get_process_delta_time()
		release_room(id)
		if not is_inside_tree():
			return
	focus = xf.origin
	_open_ready_gates(true)
	_place(pawn, xf)


func _place(pawn: Node3D, xf: Transform3D) -> void:
	if pawn != null and is_instance_valid(pawn):
		var to := Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y), xf.origin + Vector3.UP * 0.2)
		if pawn.has_method("teleport_to"):
			pawn.call("teleport_to", to)   # a pawn jumps (a kinematic body moved plainly sweeps through the props around it)
		else:
			pawn.global_transform = to   # physics-ok: not a pawn (a camera target, a plain node)
		if pawn is RigidBody3D:
			(pawn as RigidBody3D).linear_velocity = Vector3.ZERO   # physics-ok: a foreign rigid body put on a marker
		elif pawn is CharacterBody3D:
			(pawn as CharacterBody3D).velocity = Vector3.ZERO
		pawn.reset_physics_interpolation()
	if light:
		light.snap()


## Keeps a room loaded (cutscenes, set pieces) until release_room. Starts loading it now.
func preload_room(room_id: String) -> void:
	if not recs.has(room_id):
		return
	_pins[room_id] = int(_pins.get(room_id, 0)) + 1
	if not rooms_loaded.has(room_id) and not _queue.has(room_id) and _building != room_id:
		_queue.append(room_id)


func release_room(room_id: String) -> void:
	if _pins.has(room_id):
		_pins[room_id] = int(_pins[room_id]) - 1
		if int(_pins[room_id]) <= 0:
			_pins.erase(room_id)


# --- streaming --------------------------------------------------------------------------------------------

## Where the local player is (streaming follows it: story mode is single-player).
func player_position() -> Vector3:
	var m := Game.match_node
	if m != null:
		for p in m.local_participants():
			if p.pawn != null and is_instance_valid(p.pawn):
				return p.pawn.global_position
	return focus


## Where the local view is (lighting and sound follow the camera).
func view_position() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else player_position()


## The rooms that should be in memory around the focus: the room the player is in and ONE neighbour, the
## one behind the closest door (from a room that is the hallway, always; from the hallway, once its door is
## within LOAD_NEAR). A neighbour already held stays until another door is HYSTERESIS closer or it is past
## UNLOAD_FAR. Memory: two rooms fit the budgets on High and Low; three or four do not (docs/HOUSE.md).
## Pinned rooms (preload_room) come on top.
func _desired() -> Array:
	var want: Array = []
	# crawling through a lock-step passage (cat flap, vent): only the room ahead, nothing else
	var pz := passage_at(focus)
	var was := _in_passage
	_in_passage = not pz.is_empty() and not _passage_blocked(pz)
	if _in_passage != was:
		events.append("%.2f passage %s (came from %s, blocked %s, focus %s)" % [_now(), ("in " + str(pz.kind)) if _in_passage else "out",
			_came_from, str(_passage_blocked(pz)) if not pz.is_empty() else "-", str(focus.snapped(Vector3.ONE))])
	if _in_passage:
		# the far side from the room the player came in from (sticky until it leaves the passage)
		var dest := str(pz.b) if _came_from == str(pz.a) else (str(pz.a) if _came_from == str(pz.b) else "")
		if dest == "":
			dest = str(pz.b) if (focus - (pz.pos as Vector3)).dot(pz.normal) >= 0.0 else str(pz.a)
		want.append(dest)
		for id: String in _pins:
			if not want.has(id):
				want.append(id)
		return want
	var cur := room_of(focus)
	_came_from = cur
	want.append(cur)
	var best := ""
	var best_s := INF
	var best_d := INF
	var held := ""
	var held_s := INF
	var held_d := INF
	var heading := Vector2(_heading.x, _heading.z)
	for d: Dictionary in doors:
		var other := ""
		if d.a == cur:
			other = d.b
		elif d.b == cur:
			other = d.a
		if other == "" or d.kind != "door":
			continue   # (passages are lock-step: their far room loads only once the player is inside)
		var to := Vector2(d.pos.x - focus.x, d.pos.z - focus.z)
		# distance to the opening in 3D: a shut door is only its crawl gap at the floor, so a toy flying or
		# climbing high in the hallway is not "at" it (the ch.7 flight made rooms load / free in a loop)
		var dy := maxf(0.0, absf(focus.y - float(d.pos.y)) - (_door_reach_h(d)))
		var dist := sqrt(to.length_squared() + dy * dy)
		# doors ahead of the player count as closer (walking past one door towards another must not flip)
		var ahead := clampf(heading.dot(to / maxf(to.length(), 0.01)), 0.0, 1.0) if heading.length() > 0.2 else 0.0
		# a shut door: its room is only wanted near the crawl gap (or walking at it along the floor), not
		# prefetched across the hallway or by a toy flying past; behind a shut, locked one only right at the
		# gap (story chapters keep their memory to the hallway alone). Once loaded it is let go again past
		# the limit + 16, after its dwell.
		if _door_reach_h(d) < 10.0:
			var lim := LOCKED_NEAR if _door_barred(d) else (SHUT_APPROACH if dy < 6.0 and ahead > 0.6 else SHUT_NEAR)
			var is_held := rooms_loaded.has(other) or _building == other
			var fresh := _now() - float(_loaded_at.get(other, -INF)) < MIN_DWELL
			if (not is_held and dist > lim) or (is_held and dist > maxf(lim, SHUT_NEAR) + 16.0 and not fresh and _building != other):
				continue
		var score := dist - AHEAD_BONUS * ahead
		if score < best_s:
			best_s = score
			best_d = dist
			best = other
		if (rooms_loaded.has(other) or _building == other) and score < held_s:
			held_s = score
			held_d = dist
			held = other
	var pick := best
	var pick_d := best_d
	# a held room is let go early once the player walks away from its door (prefetch the one ahead), but
	# only for a door that is really near (SWITCH_NEAR: circling or hovering mid-hallway never flips) and
	# never before it has been loaded MIN_DWELL seconds
	# (the dwell never holds against a door the player is right at: that room is needed now)
	var dwell := held != "" and _now() - float(_loaded_at.get(held, -INF)) < MIN_DWELL and best_d > HOLD_NEAR
	var leaving := held != "" and not dwell and held_d > 12.0 and heading.length() > 0.5 and held_s > held_d - 1.0 and best != held 		and best_s < best_d - 5.0 and best_d < SWITCH_NEAR
	# (right at another door, 22, while the held one is past HOLD_NEAR: that room is needed, whatever the
	# heading says)
	var swap := best != held and not dwell and held_d > HOLD_NEAR and ((best_d < SWITCH_NEAR and best_s < held_s - HYSTERESIS) or best_d < REVEAL_NEAR)
	if held != "" and not leaving and not swap and held_d < UNLOAD_FAR:
		pick = held
		pick_d = held_d
	if pick != "" and (cur != Apartment.HUB or pick_d < LOAD_NEAR or pick == held):
		want.append(pick)
	for id: String in _pins:
		if not want.has(id):
			want.append(id)
	return want


## How high above the floor a door's opening reaches for streaming: the whole opening when it is open (or
## a still, ajar leaf without Interact objects), the crawl gap when it is shut.
func _door_reach_h(d: Dictionary) -> float:
	var did := str(d.get("door_id", ""))
	if did == "" or not Interact.build_objects():
		return float(d.get("h", 72.0))
	return float(d.get("h", 72.0)) if bool(Interact.get_state(did).get("open", true)) else 4.0


## A door that is shut and locked (Interact): story chapters keep rooms closed this way.
func _door_barred(d: Dictionary) -> bool:
	var did := str(d.get("door_id", ""))
	if did == "" or not Interact.build_objects() or not Interact.has_method("is_locked") or not Interact.is_locked(did):
		return false
	return not bool(Interact.get_state(did).get("open", false))


func _process(dt: float) -> void:
	if not auto_stream:
		_open_ready_gates(false)
		return
	var prev := focus
	focus = player_position()
	var mv := focus - prev
	mv.y = 0.0
	if mv.length() > 0.02 and mv.length() < 20.0:
		_heading = _heading.lerp(mv.normalized(), minf(dt * 4.0, 1.0))
	else:
		_heading = _heading.lerp(Vector3.ZERO, minf(dt * 1.5, 1.0))   # standing still (or teleported): no stale "ahead"
	var tpoll := Time.get_ticks_usec()
	var had := RigSkin._jobs.size()
	RigSkin.poll()
	if had > RigSkin._jobs.size() and (Time.get_ticks_usec() - tpoll) > 20000:
		events.append("%.2f rig poll stored %d in %.0f ms" % [_now(), had - RigSkin._jobs.size(), (Time.get_ticks_usec() - tpoll) / 1000.0])
	if not _prewarm_queue.is_empty():
		_prewarm_one(_prewarm_queue.pop_front())
	var want := _desired()
	for id: String in want:
		if not rooms_loaded.has(id) and _building != id and not _queue.has(id):
			_queue.append(id)
			events.append("%.2f queue %s" % [_now(), id])
	_queue.sort_custom(func(a: String, b: String) -> bool: return _door_dist(a) < _door_dist(b))
	# drop queued rooms no longer wanted; build the next one once there is room for it (unload first)
	for q in _queue.duplicate():
		if not want.has(q):
			_queue.erase(q)
	# a streamed build nobody wants any more (the player turned to another door) is dropped at its next
	# step instead of finishing first: the wanted room starts seconds earlier. Never blocks.
	if _building != "" and not want.has(_building) and not _queue.is_empty() and _building_root 			and is_instance_valid(_building_root) and not _building_root.has_meta("abandoned"):
		events.append("%.2f abandon build %s (want %s)" % [_now(), _building, str(_queue)])
		_building_root.set_meta("abandoned", true)
		if _task_job:
			_task_job["cancel"] = true
	var room_for := want.size() if _in_passage else maxi(MAX_ROOMS, want.size())   # lock-step: one room at a time
	if _building == "" and not _queue.is_empty() and rooms_loaded.size() < room_for:
		_build(_queue.pop_front(), true)
	for id: String in rooms_loaded.keys():
		if not want.has(id) and _building != id:
			_try_unload(id, dt)
	_open_ready_gates(false)


## Rooms build on a worker thread: everything they load lazily is loaded here first, on the main thread
## (scripts compiled off the main thread raced with the main thread's global lookups once: a material came
## out without its shader).
func _warm_for_threads() -> void:
	MeshBake.warm()
	Mats.surface_shader()
	Mats.wallpaper_shader()
	Mats.toy_shader()
	for dir in ["res://src/interact/objects/", "res://src/map/house/"]:
		var da := DirAccess.open(dir)
		if da == null:
			continue
		for f in da.get_files():
			var n := f.trim_suffix(".remap").trim_suffix("c")   # (exported builds list "x.gd.remap" / "x.gdc")
			if n.ends_with(".gd") and ResourceLoader.exists(dir + n):
				load(dir + n)
	for path in ["res://src/interact/interact_item.gd", "res://src/interact/interact_fx.gd", "res://src/map/book_prop.gd"]:
		if ResourceLoader.exists(path):
			load(path)


## Live reflection probes anywhere under the House: loaded rooms, rooms still being freed piece by piece,
## a build in flight. The atlas has `reflection_count` slots (4); one more probe than that is a fatal
## engine error (ch.7 ending on High), so a room only gets a probe while this stays under _probe_cap().
func _probe_count() -> int:
	var n := 0
	for pr in find_children("*", "ReflectionProbe", true, false):
		if not pr.is_queued_for_deletion():
			n += 1
	return n


## Probes the House may keep: the atlas slots minus one (headroom for a probe outside the House), at most
## MAX_PROBES.
static func _probe_cap() -> int:
	var slots := int(ProjectSettings.get_setting("rendering/reflections/reflection_atlas/reflection_count", 4))
	return clampi(slots - 1, 0, MAX_PROBES)


func _physics_process(dt: float) -> void:
	var m := Game.match_node
	if m == null:
		return
	for p in m.participants:
		if p.pawn == null or not is_instance_valid(p.pawn):
			continue
		var r := room_of(p.pawn.global_position)
		if _where.get(p.id, "") != r:
			_where[p.id] = r
			room_entered.emit(p, r)
	_freeze_t -= dt
	if _freeze_t <= 0.0:
		_freeze_t = 0.25
		_freeze_pawns()


func _door_dist(id: String) -> float:
	var best := INF
	for d: Dictionary in doors:
		if d.a == id or d.b == id:
			best = minf(best, Vector2(focus.x - d.pos.x, focus.z - d.pos.z).length())
	return best


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Builds a room under its own root, placed by its transform. sliced = spread over frames (streaming);
## otherwise at once (match start, teleports).
func _build(id: String, sliced: bool) -> void:
	if rooms_loaded.has(id):
		return   # (never two roots for one room: the second one leaked, drawn and never freed)
	if _building == id and not sliced:
		_cancel_streamed_build()   # a blocking build of the room that is streaming: drop the streamed one
	var rec: Dictionary = recs[id]
	_building = id
	var t0 := Time.get_ticks_usec()
	var sl := {"t": t0, "max": 0.0, "frames": 1, "work": 0.0}
	events.append("%.2f build %s (%s)" % [_now(), id, "sliced" if sliced else "now"])
	var m: Dictionary = rec.map
	var room: Dictionary = rec.room
	var size: Vector3 = rec.size
	var bit := int(rec.bit)
	# built outside the tree, put on the room's render layer, then added in one go: render layers and light
	# masks never change on instances already in the scene (doing that crashed the renderer on free)
	var root := Node3D.new()
	root.name = "Room_" + id
	root.transform = rec.xform
	root.set_meta("room_id", id)   # interactables take their id prefix from it (docs/INTERACTION.md)
	_building_root = root
	if sliced and PREWARM_RIGS:
		_queue_prewarm(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(m.get("name", "room"))   # same as MapBuilder.build: the same props as the single-room map
	var steps := {}
	var mark := Time.get_ticks_usec()
	var mood := Lighting.mood_of(room)
	var phys: Array = []
	var threaded := sliced and THREADED and not ("--house_nothread" in OS.get_cmdline_user_args())
	if threaded:
		# the heavy part (shell, decor, merges, every prop) on a worker thread: the nodes are outside the
		# tree and the MeshGen / Mats / RoomMats caches are mutex-guarded. The main thread only polls.
		var job := {"done": false, "sem": Semaphore.new() if "--house_throttle" in OS.get_cmdline_user_args() else null,
			"frame": 0, "throttle": true}   # (frame counter: baked mesh parts load one per frame, MeshBake)
		var task := WorkerThreadPool.add_task(func() -> void:
			_build_static(id, root, rng, mood, phys, job), false, "house_build_" + id)
		_task = task
		_task_sem = job.sem
		_task_job = job
		_pending_root = root
		while true:
			# the match is ending: _exit_tree already waited for the task (its id is gone: don't poll it)
			# and frees _pending_root
			if not is_inside_tree() or _task != task:
				return
			if WorkerThreadPool.is_task_completed(task):
				break
			if job.sem:
				(job.sem as Semaphore).post()   # --house_throttle: one piece of work per frame
			job["frame"] = int(job.frame) + 1
			await get_tree().process_frame
			sl.frames = int(sl.frames) + 1
		WorkerThreadPool.wait_for_task_completion(task)
		_task = -1
		_pending_root = null
		if _gone(root):
			return   # (abandoned: the player went elsewhere while it built)
		steps.merge(job.get("steps", {}))
		steps["thread_ms"] = (Time.get_ticks_usec() - mark) / 1000.0
		sl.t = Time.get_ticks_usec()
	else:
		var job := {"sliced": sliced, "sl": sl}
		await _build_static(id, root, rng, mood, phys, job)
		if _gone(root):
			return
		steps.merge(job.get("steps", {}))
	mark = Time.get_ticks_usec()
	Lighting.build(room, size, root, true)
	# the project keeps 4 reflection probe slots (memory): the window-less hallway has none, and a room only
	# gets one while fewer than MAX_PROBES loaded rooms have one
	var probe := root.get_node_or_null("ReflectionProbe")
	if probe and (not MapBuilder.has_window(room) or _probe_count() >= _probe_cap()):
		probe.free()   # (the root is not in the tree yet: free at once)
	steps["light"] = (Time.get_ticks_usec() - mark) / 1000.0
	var props := root.get_node("Props") as Node3D
	mark = Time.get_ticks_usec()
	Lighting.current = mood
	Lighting.practicals(m, props, root)
	_restore_props(id, phys, root)
	_relayer(root, bit)
	steps["relayer"] = (Time.get_ticks_usec() - mark) / 1000.0
	if sliced:
		await _slice(sl, true)
		if _gone(root):
			return
	mark = Time.get_ticks_usec()
	add_child(root)
	var mobile := root.find_child("Mobile", true, false) as Node3D   # the bedroom's space mobile turns (needs the tree)
	if mobile:
		mobile.create_tween().set_loops().tween_property(mobile, "rotation:y", TAU, 60.0).as_relative()
	var headless := DisplayServer.get_name() == "headless"
	if not headless and not Lighting.off("contact"):
		ContactShadows.create(size, root, phys)
	if Game.match_node != null and not headless and not Lighting.off("ambience"):
		Ambience.build(m, size, root)
	steps["enter"] = (Time.get_ticks_usec() - mark) / 1000.0
	if sliced:
		await _slice(sl, true)
		if _gone(root):
			return
	mark = Time.get_ticks_usec()
	WorldBatch.batch_layer = bit
	var bake_key := id + ("_ix" if Interact.build_objects() else "")
	if sliced:
		await _slice(sl, true)   # (closes the frame's measured stretch before the batch pass)
		if _gone(root):
			return
		mark = Time.get_ticks_usec()
		MeshBake.begin(bake_key, "batch")
		var wb: WorldBatch = await WorldBatch.apply_sliced(root, BUILD_SLICE_MS)
		var bkb := MeshBake.end("batch")
		if not bkb.is_empty():
			steps["bake_batch"] = "%d hit / %d live%s" % [bkb.hits, bkb.misses, (", wrote " + str(bkb.wrote).get_file()) if str(bkb.wrote) != "" else ""]
		if _gone(root):
			return
		if wb:
			sl.max = maxf(float(sl.max), wb.worst_slice_ms)
			steps["batch_worst"] = wb.worst_slice_ms
		sl.t = Time.get_ticks_usec()
	else:
		MeshBake.begin(bake_key, "batch")
		WorldBatch.apply(root)
		var bkb := MeshBake.end("batch")
		if not bkb.is_empty():
			steps["bake_batch"] = "%d hit / %d live%s" % [bkb.hits, bkb.misses, (", wrote " + str(bkb.wrote).get_file()) if str(bkb.wrote) != "" else ""]
	WorldBatch.batch_layer = 1
	steps["batch"] = (Time.get_ticks_usec() - mark) / 1000.0
	if sliced:
		await _slice(sl, true)
		if _gone(root):
			return
	if not _props_saved.has(id):
		PhysicsProp.seat_all(phys)   # first build: nothing sunk into a rug or the prop under it (restored rooms are as they lay)
	_register_props(id, phys)
	if rooms_loaded.has(id) and rooms_loaded[id] != root:
		# another build of this room finished first (should not happen any more: teleports cancel the
		# streamed build): keep that one, drop this one entirely
		push_warning("House: %s was built twice: dropping the second root" % id)
		events.append("%.2f duplicate build %s dropped" % [_now(), id])
		_building = "" if _building == id else _building
		_dispose(root)
		return
	rooms_loaded[id] = root
	_loaded_at[id] = _now()
	_building_root = null
	_building = ""
	sl.work += (Time.get_ticks_usec() - sl.t) / 1000.0
	sl.max = maxf(sl.max, (Time.get_ticks_usec() - sl.t) / 1000.0)
	var st: Dictionary = stats.get(id, {"loads": 0})
	st.loads = int(st.loads) + 1
	st["ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	st["work_ms"] = sl.work
	st["frames"] = sl.frames
	st["slice_max_ms"] = sl.max
	st["phys"] = phys.size()
	st["steps"] = steps
	stats[id] = st
	print("[house] %s loaded: %.0f ms over %d frames (work %.0f ms, worst frame %.1f ms), %d physics props %s" % [id, st.ms, sl.frames, sl.work, sl.max, phys.size(), str(steps)])
	events.append("%.2f loaded %s %.0f ms / %d frames, worst frame %.1f ms; steps %s" % [_now(), id, st.ms, sl.frames, sl.max, str(steps)])
	_nav_for(id, root)
	_spawn_toys(id, sliced)
	if light:
		light.prepare_room(id)
	room_loaded.emit(id)


## The static part of a room (outside the tree): shell, decor, merges and every prop. Runs on a worker
## thread for streamed rooms (job.done), else on the main thread (job.sliced: yields between pieces).
func _build_static(id: String, root: Node3D, rng: RandomNumberGenerator, mood: Dictionary, phys: Array, job: Dictionary) -> void:
	var rec: Dictionary = recs[id]
	var m: Dictionary = rec.map
	var room: Dictionary = rec.room
	var size: Vector3 = rec.size
	var sliced := bool(job.get("sliced", false))
	var sl: Dictionary = job.get("sl", {})
	var sem: Semaphore = job.get("sem")   # worker thread: wait for the main thread's go between pieces
	var steps := {}
	MeshBake.begin(id + ("_ix" if Interact.build_objects() else ""), "merge", job)
	var mark := Time.get_ticks_usec()
	MapBuilder._room(room, size, root)
	var shell := root.get_child(root.get_child_count() - 1) as Node3D
	steps["shell"] = (Time.get_ticks_usec() - mark) / 1000.0
	if sliced:
		await _slice(sl, true)
		if _gone(root):
			return
	if sem:
		sem.wait()
	mark = Time.get_ticks_usec()
	if not ("--house_nomerge" in OS.get_cmdline_user_args()):
		MeshMerge.merge(shell)
	steps["merge"] = (Time.get_ticks_usec() - mark) / 1000.0
	if sliced:
		await _slice(sl, true)
		if _gone(root):
			return
	var props := Node3D.new()
	props.name = "Props"
	root.add_child(props)
	var prop_ms := 0.0
	var prop_max := 0.0
	Lighting.current = mood   # (the desk lamp reads it)
	for p in m.get("props", []):
		mark = Time.get_ticks_usec()
		var body := PropCatalog.build(str(p.get("type", "block")), p.get("params", {}), rng)
		body.position = MapBuilder.v3(p.get("pos"))
		body.rotation.y = deg_to_rad(float(p.get("rot", 0.0)))
		MeshMerge.merge(body)
		MapBuilder._merge_bodies(body)
		props.add_child(body)
		MapBuilder._collect_props(body, phys)
		var pm := (Time.get_ticks_usec() - mark) / 1000.0
		prop_ms += pm
		if pm > prop_max:
			prop_max = pm
			steps["prop_max_type"] = str(p.get("type"))
		if sliced:
			await _slice(sl, false)
			if _gone(root):
				return
		if sem:
			sem.wait()
		if job.get("cancel", false):
			MeshBake.end_discard()
			return   # (the match is ending)
	steps["props"] = prop_ms
	steps["prop_max"] = prop_max
	var bk := MeshBake.end()
	if not bk.is_empty():
		steps["bake"] = "%d hit / %d live, load %.0f ms%s" % [bk.hits, bk.misses, bk.load_ms, (", wrote " + str(bk.wrote).get_file()) if str(bk.wrote) != "" else ""]
	job["steps"] = steps
	job["done"] = true


## Stops the worker-thread build, if any: asks it to stop (cancel flag, throttle semaphore) and waits at most
## timeout_ms. Never blocks outright: the worker's mesh read-backs are synchronous RenderingServer calls the
## main thread services (single-safe thread model), so the wait pumps the server. A build that does not
## stop in time is detached: its half-built root is left alone (a small leak beats freeing nodes a worker
## still touches). Every exit path (match replaced, quit to menu, quit) goes through here.
func _stop_worker(timeout_ms: int) -> bool:
	if _task < 0:
		return true
	var task := _task
	if _task_job:
		_task_job["cancel"] = true
	if _task_sem:
		for i in 1024:   # let the worker run to its end without waiting for frames
			_task_sem.post()
	var t0 := Time.get_ticks_msec()
	while not WorkerThreadPool.is_task_completed(task) and Time.get_ticks_msec() - t0 < timeout_ms:
		RenderingServer.force_sync()
		OS.delay_msec(1)
	var done := WorkerThreadPool.is_task_completed(task)
	if done:
		WorkerThreadPool.wait_for_task_completion(task)
		if _pending_root and is_instance_valid(_pending_root) and not _pending_root.is_inside_tree():
			_pending_root.queue_free()   # (never added to the tree: the awaiting build sees _task changed)
	else:
		push_warning("House: a room build did not stop within %d ms: detached" % timeout_ms)
	print("[house] worker build stopped in %d ms (%s)" % [Time.get_ticks_msec() - t0, "done" if done else "detached"])
	_task = -1
	_task_job = {}
	_task_sem = null
	_pending_root = null
	return done


## Drops the streamed build in flight (teleport into the room being built): the worker stops, a sliced
## build sees the cancel mark on its root at its next step and frees it.
func _cancel_streamed_build() -> void:
	if _building == "":
		return
	events.append("%.2f cancel build %s" % [_now(), _building])
	if _building_root and is_instance_valid(_building_root):
		_building_root.set_meta("cancelled", true)
	_stop_worker(STOP_WAIT_MS)
	_building = ""
	_building_root = null


## A streamed build resumed after the House left the tree (a story match replaced quickly, quit): drop
## the half-built room (never added to the tree) and stop. Every await in _build is followed by this.
func _gone(root: Variant) -> bool:   # (untyped: root may already be freed)
	var cancelled := is_instance_valid(root) and (root as Node).has_meta("cancelled")
	var abandoned := is_instance_valid(root) and (root as Node).has_meta("abandoned")
	if is_inside_tree() and not is_queued_for_deletion() and is_instance_valid(root) and not cancelled and not abandoned:
		return false
	if abandoned:
		events.append("%.2f dropped build %s" % [_now(), str((root as Node).get_meta("room_id", "?"))])
	if is_instance_valid(root):
		if (root as Node).is_inside_tree():
			(root as Node).queue_free()
		else:
			(root as Node).free()
	if not cancelled:
		_building = ""   # (a cancelled build already gave its slot to the next one)
	return true


## Yields to the next frame when this frame's build work is over budget (always when force).
func _slice(sl: Dictionary, force: bool) -> void:
	var ms := (Time.get_ticks_usec() - int(sl.t)) / 1000.0
	if not force and ms < BUILD_SLICE_MS:
		return
	sl.max = maxf(float(sl.max), ms)
	sl.work = float(sl.work) + ms
	if not is_inside_tree():
		return   # (the House left the tree mid-build: the caller sees _gone)
	await get_tree().process_frame
	sl.t = Time.get_ticks_usec()
	sl.frames = int(sl.frames) + 1


## Room geometry on the room's render layer, the room's lights only on it (+ pawns): no light leaks through
## the walls into the next room. Movable props stay on the default layer (they may travel to another room).
func _relayer(root: Node, bit: int) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is PhysicsProp:
			continue
		if n is GeometryInstance3D and (n as GeometryInstance3D).layers == 1:
			(n as GeometryInstance3D).layers = bit
		elif n is Light3D and not (n is DirectionalLight3D):
			(n as Light3D).light_cull_mask = bit | LIGHT_MASK_EXTRA
			(n as Light3D).visible = true
		elif n is Decal and (n as Decal).cull_mask == 1:
			(n as Decal).cull_mask = bit | 1
		stack.append_array(n.get_children())


func _try_unload(id: String, dt: float) -> void:
	# close the doorways first; wait (up to 2 s) until no closing veil is on screen
	var visible := false
	for g: Dictionary in _gates:
		if (g.rooms as Array).has(id) and not bool(g.closed) and _on_screen(g):
			visible = true
	var waited := float(_unload_wait.get(id, 0.0)) + dt
	_unload_wait[id] = waited
	if visible and waited < 2.0 and not _in_passage:   # (in a passage the player is in the dark: free at once)
		return
	_unload_wait.erase(id)
	_unload(id)


func _unload(id: String) -> void:
	var root: Node3D = rooms_loaded[id]
	for g: Dictionary in _gates:
		if (g.rooms as Array).has(id):
			_close_gate(g)
	_save_props(id)
	_despawn_toys(id)
	rooms_loaded.erase(id)
	# its reflection probe goes first, this frame, not with the piecewise free: an atlas slot must be free
	# before the next room's probe arrives
	_dispose(root)
	events.append("%.2f unloaded %s" % [_now(), id])
	print("[house] %s unloaded" % id)
	room_unloaded.emit(id)


## Frees a room a piece at a time (props one by one, then the shell's parts): freeing ~2000 nodes in one
## frame cost ~100 ms. The room is behind closed veils and out of reach meanwhile.
func _dispose(root: Node3D) -> void:
	# its reflection probe goes first, this frame, not with the piecewise free: an atlas slot must be free
	# before the next room's probe arrives (5 live probes in a 4-slot atlas is a fatal engine error)
	for pr in root.find_children("*", "ReflectionProbe", true, false):
		pr.queue_free()
	root.name = root.name + "_freeing"
	root.process_mode = Node.PROCESS_MODE_DISABLED   # (contact shadows, batch watchers: nothing updates any more)
	var pieces: Array[Node] = []
	for part in ["Props", "Room"]:
		var n := root.get_node_or_null(part)
		if n:
			pieces.append_array(n.get_children())
	var t0 := Time.get_ticks_usec()
	for n in pieces:
		if is_instance_valid(n):
			n.free()
		if (Time.get_ticks_usec() - t0) / 1000.0 > 4.0 and is_inside_tree():
			await get_tree().process_frame
			t0 = Time.get_ticks_usec()
			if not is_instance_valid(root):
				return
	if is_instance_valid(root):
		root.queue_free()
	if Settings.quality == 0 and not "--no-trim" in OS.get_cmdline_user_args():
		_trim_session_caches()


## Low (memory): once a room is gone, drop the materials and source meshes only the session caches still
## hold (free play climbed ~4 MB static over the first lap of the flat: materials of rooms that left).
## Waits for any room build on the worker thread to finish first (the caches are shared with it).
func _trim_session_caches() -> void:
	if _trim_waiting:
		return
	_trim_waiting = true
	var t := 0.0
	while is_inside_tree() and (_building != "" or t < 0.1) and t < 20.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	_trim_waiting = false
	if not is_inside_tree() or _building != "":
		return
	var t0 := Time.get_ticks_usec()
	var mats := Mats.trim_unused()
	var t1 := Time.get_ticks_usec()
	var meshes := WorldBatch.trim_mesh_cache()
	var t2 := Time.get_ticks_usec()
	events.append("%.2f trimmed %d materials (%.1f ms), %d meshes (%.1f ms)" % [_now(), mats, (t1 - t0) / 1000.0, meshes, (t2 - t1) / 1000.0])
	print("[house] trimmed %d unused materials (%.1f ms), %d source meshes (%.1f ms)" % [mats, (t1 - t0) / 1000.0, meshes, (t2 - t1) / 1000.0])


var _trim_waiting := false


# --- physics props ----------------------------------------------------------------------------------------

func _register_props(id: String, phys: Array) -> void:
	_phys[id] = phys
	var m := Game.match_node
	var base := (int(recs[id].index) + 1) * 1000
	if not _props_total.has(id):
		_props_total[id] = phys.size()   # (first build: every prop of the room, in build order)
	for i in phys.size():
		var v: Variant = phys[i]
		if v == null or not is_instance_valid(v) or (v as Node).is_queued_for_deletion():
			continue   # (broken / freed between the build's sliced steps: never cast a freed object)
		var p := v as PhysicsProp
		if not p.has_meta(&"tt_slot"):
			p.set_meta(&"tt_slot", i)   # its place in the room's build order: what its saved transform is filed under
		p.prop_id = base + int(p.get_meta(&"tt_slot"))
		if m != null:
			m.props_by_id[p.prop_id] = p


## Before freeing a room: where each of its props lies (room-local), or null when it broke.
func _save_props(id: String) -> void:
	# one entry per prop of the room in build order (null = broken / gone), whatever is left of them now:
	# filed by build slot, so a room that lost props still gets its mess back the next times it reloads
	var saved: Array = []
	saved.resize(int(_props_total.get(id, (_phys.get(id, []) as Array).size())))
	var moving := {}
	var root: Node3D = rooms_loaded[id]
	var inv := root.global_transform.affine_inverse()
	var m := Game.match_node
	for p in _phys.get(id, []):
		if p == null or not is_instance_valid(p):
			continue
		var slot := int((p as Node).get_meta(&"tt_slot", -1))
		if slot >= 0 and slot < saved.size() and not (p as PhysicsProp).broken and not (p as Node).is_queued_for_deletion():
			saved[slot] = inv * (p as Node3D).global_transform
			if not (p as PhysicsProp).sleeping and not (p as PhysicsProp).freeze:
				moving[slot] = true   # still falling / rolling: it must not come back hanging in the air
		if m != null:
			m.unregister_prop(p)
	_props_saved[id] = saved
	_props_moving[id] = moving
	_phys.erase(id)


## After rebuilding a room (still outside the tree): props back where they were left, broken ones gone.
func _restore_props(id: String, phys: Array, root: Node3D) -> void:
	var saved: Array = _props_saved.get(id, [])
	if saved.size() != phys.size():
		return
	for i in phys.size():
		var v: Variant = phys[i]
		if v == null or not is_instance_valid(v):
			phys[i] = null
			continue
		var p := v as PhysicsProp
		p.set_meta(&"tt_slot", i)
		if saved[i] == null:
			p.get_parent().remove_child(p)
			p.free()
			phys[i] = null
			continue
		var chain := Transform3D.IDENTITY   # parent chain up to the room root
		var n: Node = p.get_parent()
		while n != null and n != root:
			chain = (n as Node3D).transform * chain
			n = n.get_parent()
		p.transform = chain.affine_inverse() * (saved[i] as Transform3D)
		p.sleeping = true
		if (_props_moving.get(id, {}) as Dictionary).has(i):
			p.set_meta(&"tt_wake", true)   # it was moving when the room left: awake again, it finishes its fall (PhysicsProp._ready)
	var kept: Array = []
	for p in phys:
		if p != null:
			kept.append(p)
	phys.clear()
	phys.append_array(kept)


# --- toys ---------------------------------------------------------------------------------------------------

func _spawn_toys(id: String, sliced := false) -> void:
	var m := Game.match_node
	if m == null or m.client_mode or not bool(m.config.get("house_toys", true)):
		return
	if not _spawners.has(id):
		var list: Array = []
		for t in (recs[id].map as Dictionary).get("toys", []):
			list.append({"type": str(t.get("type")), "xform": (recs[id].xform as Transform3D) * MapBuilder._xform(t), "toy": null, "timer": 0.0, "room": id})
		_spawners[id] = list
	var t0 := Time.get_ticks_usec()
	for sp: Dictionary in _spawners[id]:
		if sliced and (Time.get_ticks_usec() - t0) / 1000.0 > BUILD_SLICE_MS:   # a toy rig is heavy: a few per frame
			if not is_inside_tree():
				return
			await get_tree().process_frame
			t0 = Time.get_ticks_usec()
			if not rooms_loaded.has(id) or not is_inside_tree():
				return
		if sp.toy == null or not is_instance_valid(sp.toy):
			# its kind's rig geometry is baking on a worker (prewarm): wait for it rather than bake it here
			var waited := 0
			while sliced and RigSkin.is_pending(str(sp.type)) and waited < 600 and is_inside_tree():
				await get_tree().process_frame
				waited += 1
			if not rooms_loaded.has(id) or not is_inside_tree():
				return
			var tt := Time.get_ticks_usec()
			var toy := ToyRegistry.create(str(sp.type))
			if toy == null:
				continue
			toy.net_id = m._alloc_net_id()
			toy.spawner = null
			toy.transform = sp.xform   # placed before it enters the world (a body moved after it was added sweeps: Pawn.teleport_to)
			m.pawns_root.add_child(toy)
			var tms := (Time.get_ticks_usec() - tt) / 1000.0
			if tms > 40.0:   # (a toy kind's first spawn bakes its rig + LODs on the main thread)
				events.append("%.2f toy %s spawned in %.0f ms (main thread)" % [_now(), str(sp.type), tms])
			toy.global_transform = sp.xform   # physics-ok: the same place it was given before entering the tree
			toy.reset_physics_interpolation()
			toy.destroyed.connect(m._on_pawn_destroyed)
			sp.toy = toy
		if not m.toy_spawners.has(sp):
			m.toy_spawners.append(sp)


## Toy kinds of a room about to stream in whose rig geometry is not cached: baked ahead on a worker.
func _queue_prewarm(id: String) -> void:
	var m := Game.match_node
	if m == null or m.client_mode or not bool(m.config.get("house_toys", true)):
		return
	for t in (recs[id].map as Dictionary).get("toys", []):
		var kind := str(t.get("type"))
		if not _prewarm_queue.has(kind) and not RigSkin._cache.has(kind) and not RigSkin.is_pending(kind):
			_prewarm_queue.append(kind)


## Builds one toy's model off the tree (its _build: 20-55 ms, main thread) and hands it to RigSkin.prewarm,
## which bakes the shared rig geometry on a worker. The toy itself is freed right away.
func _prewarm_one(kind: String) -> void:
	if RigSkin._cache.has(kind) or RigSkin.is_pending(kind):
		return
	var tp := Time.get_ticks_usec()
	var toy := ToyRegistry.create(kind)
	if toy == null:
		return
	toy.model = Node3D.new()
	toy.model.name = "Model"
	toy.add_child(toy.model)
	toy._build()
	var started := RigSkin.prewarm(toy.model, toy._rig_key())
	toy.free()
	events.append("%.2f prewarm rig %s%s, main thread %.0f ms" % [_now(), kind, "" if started else " (cached)", (Time.get_ticks_usec() - tp) / 1000.0])


## Unoccupied toys still in the room are freed (their spot remembered); toys driven elsewhere stay.
func _despawn_toys(id: String) -> void:
	var m := Game.match_node
	for sp: Dictionary in _spawners.get(id, []):
		if m != null:
			m.toy_spawners.erase(sp)
		var toy: Variant = sp.toy
		if toy == null or not is_instance_valid(toy):
			sp.toy = null
			continue
		var pawn := toy as Pawn
		if pawn.occupant == null and room_of(pawn.global_position) == id:
			sp.xform = pawn.global_transform
			pawn.queue_free()
			sp.toy = null


## Pawns standing in a room that is not loaded (no floor under them) sleep, hidden, until it is back.
func _freeze_pawns() -> void:
	var m := Game.match_node
	if m == null:
		return
	for n in m.pawns_root.get_children():
		var pw := n as Node3D
		if pw == null:
			continue
		var r := room_of(pw.global_position)
		var off := not rooms_loaded.has(r) and passage_at(pw.global_position).is_empty() and not _is_local(pw)
		var frozen := pw.process_mode == Node.PROCESS_MODE_DISABLED
		if off and not frozen:
			pw.process_mode = Node.PROCESS_MODE_DISABLED
			pw.visible = false
		elif not off and frozen and pw.has_meta("tt_house_frozen"):
			pw.process_mode = Node.PROCESS_MODE_INHERIT
			pw.visible = true
		if off and not frozen:
			pw.set_meta("tt_house_frozen", true)


func _is_local(pw: Node) -> bool:
	var m := Game.match_node
	if m == null:
		return false
	for p in m.local_participants():
		if p.pawn == pw:
			return true
	return false


# --- doorway gates and veils --------------------------------------------------------------------------------

## A gate per door: an invisible wall and a dark veil in the middle of the opening, closed while either side
## is not loaded (nobody walks into a room that is not there, nobody sees the void behind the door).
func _make_gate(d: Dictionary, at: Vector3, need: Array, depth := 2.0) -> Dictionary:
	var n: Vector3 = d.normal
	var basis := Basis(d.tangent, Vector3.UP, n)
	var body := StaticBody3D.new()
	body.name = "Gate_%s_%s" % [d.kind, "_".join(need)]
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.transform = Transform3D(basis, at + Vector3(0, float(d.h) * 0.5, 0))
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(float(d.w), float(d.h), depth)
	cs.shape = box
	body.add_child(cs)
	add_child(body)
	var veil := MeshGen.rbox(Vector3(float(d.w), float(d.h), 0.6), 0.05, Mats.toy(Color(0.035, 0.03, 0.045), 1.0, "matte"), Vector3.ZERO, body)
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.set_meta("no_merge", true)
	return {"body": body, "cs": cs, "veil": veil, "closed": true, "door": d, "rooms": need, "pos": at}


## The inside of a lock-step passage, owned by the House: floor, walls and ceiling in a dark matte, so the
## player crawling through stands on something whichever room is loaded.
func _make_tunnel(d: Dictionary) -> void:
	var basis := Basis(d.tangent, Vector3.UP, d.normal)
	var b := StaticBody3D.new()
	b.name = "Tunnel_%s" % d.kind
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.transform = Transform3D(basis, d.pos)
	add_child(b)
	var w := float(d.w)
	var h := float(d.h)
	var dep := float(d.depth)
	var dark := Mats.toy(Color(0.09, 0.08, 0.1), 0.9, "matte")
	for p in [[Vector3(w + 0.6, 0.3, dep), Vector3(0, -0.12, 0)], [Vector3(w + 0.6, 0.3, dep), Vector3(0, h + 0.15, 0)],
			[Vector3(0.3, h, dep), Vector3(-w * 0.5 - 0.1, h * 0.5, 0)], [Vector3(0.3, h, dep), Vector3(w * 0.5 + 0.1, h * 0.5, 0)]]:
		var mi := MeshGen.rbox(p[0], 0.05, dark, p[1], b)
		mi.set_meta("no_merge", true)
		PropCatalog.box_col(b, p[0], p[1])


## A locked cat flap / a shut or locked vent grille: the room beyond does not stream in.
func _passage_blocked(d: Dictionary) -> bool:
	match str(d.kind):
		"cat_flap":
			return Interact.is_locked("kitchen.cat_flap")
		"vent":
			return Interact.is_locked("bathroom.vent") or not bool(Interact.get_state("bathroom.vent").get("open", false))
	return false


## The passage's object (kitchen.cat_flap, bathroom.vent) belongs to the House, not to a room: it exists
## whichever side is loaded, so it can be used from inside the tunnel (the story's ch.5 pushes the vent grille
## from inside the duct), and pushing the grille open starts the swap. Its holder carries meta room_id
## (room a), so the ids are the same as before and its state lives in the Interact registry as ever.
## The vent grille sits 1 unit inside the bathroom's face, in front of the end veil (reachable from both sides).
func _make_passage_object(d: Dictionary) -> void:
	if not Interact.build_objects():
		return
	var n: Vector3 = d.normal
	var inset := 1.0 if d.kind == "vent" else 0.0
	var holder := Node3D.new()
	holder.name = "Passage_%s" % d.kind
	holder.set_meta("room_id", str(d.a))
	holder.transform = Transform3D(Basis(d.tangent, Vector3.UP, n), (d.pos as Vector3) - n * (float(d.depth) * 0.5 - inset))
	add_child(holder)
	match str(d.kind):
		"cat_flap":
			load("res://src/map/house/cat_flap.gd").make(holder, float(d.w), float(d.h))
		"vent":
			load("res://src/map/house/vent.gd").make(holder, float(d.w), float(d.h))


## Inside a lock-step passage? Returns the passage, or {}. In: past its end veils (1.5 inside); out
## again only once back beyond its faces (hysteresis: the swap never flickers at the threshold).
func passage_at(pos: Vector3) -> Dictionary:
	for d: Dictionary in doors:
		if d.kind == "door":
			continue
		var rel := pos - (d.pos as Vector3)
		var depth_in := float(d.depth) * 0.5 + (1.0 if _in_passage else -1.5)
		if absf(rel.dot(d.normal)) <= depth_in and absf(rel.dot(d.tangent)) <= float(d.w) * 0.5 + 0.5 and rel.y < float(d.h) + 1.0:
			return d
	return {}


func _close_gate(g: Dictionary) -> void:
	if bool(g.closed):
		return
	g.closed = true
	(g.cs as CollisionShape3D).set_deferred("disabled", false)
	(g.veil as Node3D).visible = true
	events.append("%.2f close door %s" % [_now(), g.door.b])


## Opens the gates whose two rooms are loaded: at once when forced, else when the veil is off screen or
## the player is right at it.
func _open_ready_gates(force: bool) -> void:
	for g: Dictionary in _gates:
		if not bool(g.closed):
			continue
		var d: Dictionary = g.door
		var ready := true
		for r in g.rooms:
			ready = ready and rooms_loaded.has(r)
		if not ready:
			continue
		g.closed = false
		(g.cs as CollisionShape3D).set_deferred("disabled", true)
		if force:
			(g.veil as Node3D).visible = false
		else:
			_fade_veil(g)
		events.append("%.2f open %s %s" % [_now(), d.kind, d.b])


## The veil fades out (0.4 s) instead of popping: an unshaded alpha material of the kind the effects
## already use (Mats.fx: no new shader variant), then hidden and given its opaque material back.
func _fade_veil(g: Dictionary) -> void:
	var veil := g.veil as MeshInstance3D
	var opaque := veil.material_override
	var fm := Mats.fx(Color(0.035, 0.03, 0.045, 1.0))
	veil.material_override = fm
	var tw := veil.create_tween()
	tw.tween_property(fm, "albedo_color:a", 0.0, 0.4).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		veil.visible = bool(g.closed)
		veil.material_override = opaque)


func _on_screen(g: Dictionary) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var body := g.body as Node3D
	var d: Dictionary = g.door
	for c in [Vector3.ZERO, Vector3(d.w * 0.5, d.h * 0.45, 0), Vector3(-d.w * 0.5, d.h * 0.45, 0), Vector3(d.w * 0.5, -d.h * 0.45, 0), Vector3(-d.w * 0.5, -d.h * 0.45, 0)]:
		var p := body.global_transform * (c as Vector3)
		if cam.is_position_in_frustum(p) and cam.global_position.distance_to(p) < 260.0:
			return true
	return false


# --- navigation ---------------------------------------------------------------------------------------------

## Each room bakes its own nav mesh the first time it loads (parse here, bake on a worker thread); the
## region stays when the room unloads, so paths always span every visited room. Regions meet in the
## middle of each doorway (edge connection margin set in _setup).
func _nav_for(id: String, root: Node3D, force := false) -> void:
	if "--house_nonav" in OS.get_cmdline_user_args():
		return   # (dev: measuring without navigation baking)
	if _nav.has(id) and not force:
		return
	if _nav_cache.has(id) and not force:
		_add_region(id, _nav_cache[id])
		return
	var t0 := Time.get_ticks_usec()
	var nm := NavigationMesh.new()
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.75
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.75
	nm.agent_max_slope = 46.0
	nm.region_min_size = 4.0
	nm.edge_max_error = 1.5
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Layers.WORLD
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	# the parsed geometry is in the root's (room-local) space: the bounds too, and the region carries the
	# room's transform
	var r := _local_rect(id)
	nm.filter_baking_aabb = AABB(Vector3(-r.x, -1.0, -r.y), Vector3(r.x * 2.0, float(recs[id].size.y) - 4.0, r.y * 2.0))
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, root)
	var parse_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var t1 := Time.get_ticks_msec()
	if "--house_navsync" in OS.get_cmdline_user_args():
		NavigationServer3D.bake_from_source_geometry_data(nm, src)
		_nav_cache[id] = nm
		_add_region(id, nm)
		events.append("nav %s sync: aabb %s, %d verts parsed, %d polys" % [id, str(nm.filter_baking_aabb), src.get_vertices().size() / 3, nm.get_polygon_count()])
		return
	# the bake can finish after this House is gone (match replaced): the callback must not touch `self`
	# then (a freed House's slot was seen reused by a StoryPickup: "Nonexistent function _add_region")
	var wr: WeakRef = weakref(self)
	NavigationServer3D.bake_from_source_geometry_data_async(nm, src, func() -> void:
		_nav_cache[id] = nm
		var h: Variant = wr.get_ref()
		if h == null or not (h is House) or not (h as House).is_inside_tree():
			return
		(h as House)._nav_baked(id, nm, force, parse_ms, t1))


func _nav_baked(id: String, nm: NavigationMesh, force: bool, parse_ms: float, t1: int) -> void:
	if force and _nav.has(id):   # a door moved: swap the region's mesh
		(_nav[id] as NavigationRegion3D).navigation_mesh = nm
	else:
		_add_region(id, nm)
	events.append("%.2f nav %s: parse %.0f ms (main thread), bake %d ms (thread), %d polys" % [_now(), id, parse_ms, Time.get_ticks_msec() - t1, nm.get_polygon_count()])


func _add_region(id: String, nm: NavigationMesh) -> void:
	if _nav.has(id):
		return
	var reg := NavigationRegion3D.new()
	reg.name = "Nav_" + id
	reg.navigation_mesh = nm
	reg.transform = recs[id].xform
	add_child(reg)
	_nav[id] = reg


## True when every room in `ids` has its nav region in the map (tests wait for it).
func nav_ready_for(ids: Array) -> bool:
	for id in ids:
		if not _nav.has(id):
			return false
	return true


## Total polygons of the baked rooms (navcheck log).
func nav_polygons() -> int:
	var n := 0
	for id: String in _nav:
		n += (_nav[id] as NavigationRegion3D).navigation_mesh.get_polygon_count()
	return n
