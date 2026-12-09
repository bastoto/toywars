extends Node
## Autoload "Interact": the registry of usable household objects (fridge, TV, books, taps...).
## Contract: docs/STORY_CONTRACTS.md section 1. Guide and id list: docs/INTERACTION.md.
##
## Every object has a stable string id, "<room_id>.<object>[_<n>]" (kitchen.fridge, living_room.book_3).
## The registry owns the state of every object, even while its room is unloaded: an object reads its
## state here when it is built (Interactable._ready) and only changes it through set_state on the server.
##
## Online it is server-authoritative: a client sends request(id, verb), the server validates it (mode on,
## range, lock, requirement, verb still valid), applies it and replicates the object's entry to every
## client; every peer animates and plays the sounds from the state change itself.
## Signals fire on the server / offline host only.

signal interacted(id: String, verb: String, actor: Node)
signal state_changed(id: String, state: Dictionary)
signal item_revealed(container_id: String, item_id: String)

const VERBS := ["use", "open", "close", "pull", "push", "toggle", "press", "pick_up", "drop", "insert", "read", "collect"]
## Distance slack the server allows over an object's reach (latency, capsule size).
const SERVER_SLACK := 2.5
const SAVE_VERSION := 1

var _states := {}        ## id -> Dictionary (the object's state)
var _locks := {}         ## id -> reason key ("" = locked without a reason); absent = unlocked
var _contents := {}      ## container id -> item id ("" or absent = empty)
var _requires := {}      ## id -> Array (overrides the object's own requirement)
var _live := {}          ## id -> Interactable (built objects only)
var _enabled := false
var _target_cache := {}  ## participant id -> [frame, Interactable]
var _holds := {}         ## participant id -> {id, t, need}
var _hl_mat: StandardMaterial3D
var _hl_tween: Tween
var _hl_on := {}         ## Interactable -> number of local players targeting it
## Dev: lets scripted tests skip the server's range check (never set in normal play).
var dev_ignore_range := false
## Versus with objects on: opened doors and drawers shut themselves after AUTO_CLOSE seconds, so bots
## (which ignore objects and path on the closed-door nav mesh) never stay blocked. Off in story mode
## (begin_match: mode "story"); the story lane may also set it.
var auto_close := true
const AUTO_CLOSE := 12.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# --- contract API -------------------------------------------------------------------------------------

func get_state(id: String) -> Dictionary:
	var s: Variant = _states.get(id)
	if s == null:
		var n = _live.get(id)
		return n.default_state().duplicate(true) if n else {}
	return (s as Dictionary).duplicate(true)


## Server only (ignored on clients). Merges `patch` into the object's state, replicates it and lets the
## live object (if its room is loaded) animate the change.
func set_state(id: String, patch: Dictionary) -> void:
	if not Game.is_authority():
		return
	if id == "interact.fade":
		_fade(float(patch.get("to", 1.0)), float(patch.get("time", 0.6)))
		return
	var old := get_state(id)
	var s := old.duplicate(true)
	s.merge(patch, true)
	if s == old:
		return
	_states[id] = s
	_apply_live(id, s, old, false)
	state_changed.emit(id, s.duplicate(true))
	_send_entry(id)
	_check_reveal(id, s, old)


func set_locked(id: String, locked: bool, reason_key := "") -> void:
	if not Game.is_authority():
		return
	if locked:
		_locks[id] = reason_key
	else:
		_locks.erase(id)
	_send_entry(id)


func is_locked(id: String) -> bool:
	return _locks.has(id)


func lock_reason(id: String) -> String:
	return str(_locks.get(id, ""))


## Puts `item_id` inside a container (book, drawer, fridge...). "" empties it. The item shows when the
## container is open; it is collected through the interactable "<container_id>.item" (verb collect).
func set_contents(container_id: String, item_id: String) -> void:
	if not Game.is_authority():
		return
	if item_id == "":
		_contents.erase(container_id)
	else:
		_contents[container_id] = item_id
	_send_entry(container_id)
	var n = _live.get(container_id)
	if n:
		n._refresh_item()
	if item_id != "" and bool(get_state(container_id).get("open", false)):
		item_revealed.emit(container_id, item_id)


func get_contents(container_id: String) -> String:
	return str(_contents.get(container_id, ""))


func export_state() -> Dictionary:
	return {"v": SAVE_VERSION, "states": _states.duplicate(true), "locks": _locks.duplicate(true),
		"contents": _contents.duplicate(true), "requires": _requires.duplicate(true)}


func import_state(d: Dictionary) -> void:
	if not Game.is_authority():
		return
	_states = (d.get("states", {}) as Dictionary).duplicate(true)
	_locks = (d.get("locks", {}) as Dictionary).duplicate(true)
	_contents = (d.get("contents", {}) as Dictionary).duplicate(true)
	_requires = (d.get("requires", {}) as Dictionary).duplicate(true)
	for id in _live:
		var n = _live[id]
		n._apply(get_state(id), {}, true)
		n._refresh_item()
	_send_full_all()


## Off by default in versus modes (GameMode.interactables); story mode turns it on.
func set_mode_enabled(on: bool) -> void:
	if on == _enabled:
		return
	_enabled = on
	for id in _live:
		_live[id]._set_enabled(on)
	if Game.is_online() and multiplayer.is_server():
		_rpc_enabled.rpc(on)


func is_mode_enabled() -> bool:
	return _enabled


## The live object, or null when its room is not loaded.
func find(id: String) -> Node:
	var n: Variant = _live.get(id)
	return n if n != null and is_instance_valid(n) else null


# --- extras (not in the contract, safe to ignore) ------------------------------------------------------

## Overrides an object's toy requirement (["teddy", "tank"], ["trooper"], [] = anyone).
func set_requires(id: String, kinds: Array) -> void:
	if not Game.is_authority():
		return
	_requires[id] = kinds.duplicate()
	_send_entry(id)


func requires_of(id: String) -> Array:
	if _requires.has(id):
		return _requires[id]
	var n = _live.get(id)
	return n.requires if n else []


## Server: shut `id` again after AUTO_CLOSE seconds if it is still open (versus only, see auto_close).
func schedule_auto_close(id: String) -> void:
	if not auto_close or not Game.is_authority():
		return
	get_tree().create_timer(AUTO_CLOSE).timeout.connect(func() -> void:
		if auto_close and _live.has(id) and bool(get_state(id).get("open", false)):
			set_state(id, {"open": false}))


## Dev / tests: worst case - every door and drawer open, every tap running, the TV on (bots and budget
## tests with objects on).
func dev_open_all() -> void:
	for id in _live:
		var s := get_state(id)
		if s.has("open") and not _live[id].has_method("_pull_out"):
			set_state(id, {"open": true})
		if s.has("on"):
			set_state(id, {"on": true})


## Room builders ask this: build working objects? Only in a match with objects on (config "interactables"
## or mode "story", read by begin_match before the room is built). Otherwise rooms keep their still props
## and the object scripts, sounds and materials are never loaded (static memory on Switch).
func build_objects() -> bool:
	return _enabled and Game.match_node != null


## Every registered id (live objects) - for tools and docs.
func live_ids() -> Array:
	var a := _live.keys()
	a.sort()
	return a


# --- match lifecycle (hooked from Match._ready, before the room is built) -----------------------------

func begin_match(config: Dictionary) -> void:
	_states.clear()
	_locks.clear()
	_contents.clear()
	_requires.clear()
	_target_cache.clear()
	_holds.clear()
	_hl_on.clear()
	_masks.clear()
	if _fade_rect:
		_fade_rect.color.a = 0.0
	_dark_rooms.clear()
	_enabled = bool(config.get("interactables", str(config.get("mode", "")) == "story"))
	if not _enabled:
		_release()
	auto_close = str(config.get("mode", "")) != "story"


## Versus with objects on (the opt-in): the fun extras (launch pads, puddles, loud distractions).
func is_versus() -> bool:
	return _enabled and auto_close


# --- a screen fade the story data can drive through the Interact API ---------------------------------
# {"do": "set_state", "id": "interact.fade", "patch": {"to": 1.0, "time": 0.6}} fades to black (to 0.0: back),
# e.g. to hide a blocking room build behind a teleport (ch.7's morning). Local, cosmetic.
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _fade_tween: Tween


func _fade(to: float, time: float) -> void:
	if _fade_layer == null:
		_fade_layer = CanvasLayer.new()
		_fade_layer.layer = 50
		_fade_rect = ColorRect.new()
		_fade_rect.color = Color(0, 0, 0, 0)
		_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fade_layer.add_child(_fade_rect)
		add_child(_fade_layer)
	if _fade_tween:
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade_rect, "color:a", clampf(to, 0.0, 1.0), maxf(time, 0.01))


# --- Lumen's winding key: hallway.lantern rides on the story's lantern node ("Lumen") -------------------
var _lumen_poll := 0.0


func _process(delta: float) -> void:
	_lumen_poll -= delta
	if _lumen_poll > 0.0 or not _enabled:
		return
	_lumen_poll = 0.5
	var m = Game.match_node
	if m == null or m.world_root == null:
		return
	var lu: Node = m.world_root.get_node_or_null("Lumen")
	# only once the story unlocks the key (ch.7, after the shadow fight): the script and its meshes stay
	# out of memory through the chapter's fights
	if lu and lu.get_node_or_null("LumenKeyRoot") == null and not is_locked("hallway.lantern"):
		load("res://src/interact/objects/lantern.gd").attach(lu)


# --- darkness: room_light.gd is loaded only once a room's curtains have been shut ---
var _dark_rooms := {}


func room_light_refresh(n: Node) -> void:
	var room := str(n.get("id")).get_slice(".", 0)
	if not bool(get_state(room + ".curtains").get("open", true)):
		_dark_rooms[room] = true
	if _dark_rooms.has(room):
		load("res://src/interact/objects/room_light.gd").refresh(n)


# --- sound masks: a TV at full volume drowns the footsteps around it (Sfx.play_at asks masks_step) ---
var _masks := {}


func set_mask(key: String, pos: Vector3, radius: float) -> void:
	_masks[key] = [pos, radius * radius]


func clear_mask(key: String) -> void:
	_masks.erase(key)


func masks_step(pos: Vector3) -> bool:
	for k in _masks:
		var z: Array = _masks[k]
		if pos.distance_squared_to(z[0]) < float(z[1]):
			return true
	return false


## After the room is built (server): spawn points under a floor-standing object that only exists with
## objects on (the bathroom washing machine) move out, towards the middle of the room, until clear.
func clear_spawns(info: Dictionary) -> void:
	_course_markers(info)
	if not _enabled or not is_inside_tree():
		return
	for n in get_tree().get_nodes_in_group("ix_spawn_block"):
		var blk := n as Node3D
		if blk == null or not blk.is_inside_tree():
			continue
		var half: Vector2 = blk.get_meta("ix_block", Vector2(8, 8)) + Vector2(3.0, 3.0)
		var inv := blk.global_transform.affine_inverse()
		for sp in info.get("spawns", []):
			var xf: Transform3D = sp.xform
			var lp := inv * xf.origin
			if absf(lp.x) > half.x or absf(lp.z) > half.y:
				continue
			var dir := Vector3(-blk.global_position.x, 0, -blk.global_position.z).normalized()
			if dir == Vector3.ZERO:
				dir = Vector3.BACK
			for k in 60:
				xf.origin += dir
				lp = inv * xf.origin
				if absf(lp.x) > half.x or absf(lp.z) > half.y:
					break
			sp.xform = xf


## Toy challenge courses (assets/story/side/ix_ch_*.json) need checkpoints where the house has no named
## marker: src/interact/courses.gd (generated by tools/story/make_challenges.py) lists them per room, room-local [x, y, z], and they join the
## apartment's room markers (`<room>.ixc_*`) so the story resolves them like any other marker. Only in the
## apartment (story); existing markers are never replaced.
## (Contract request: a `markers` field in side-quest files would make this unnecessary.)
func _course_markers(info: Dictionary) -> void:
	var house = info.get("house")
	if house == null or not ("recs" in house):
		return
	var data: Dictionary = load("res://src/interact/courses.gd").MARKERS
	for room_id in data:
		if not house.recs.has(room_id):
			continue
		var room: Dictionary = house.recs[room_id].room
		var mk: Dictionary = room.get("markers", {})
		for k in data[room_id]:
			if not mk.has(k):
				var v: Array = data[room_id][k]
				# [x, y, z] or [x, y, z, yaw_deg]
				mk[k] = Transform3D(Basis(Vector3.UP, deg_to_rad(float(v[3]))), Vector3(v[0], v[1], v[2])) if v.size() >= 4 else v
		room["markers"] = mk


## Objects off: drop what earlier matches with objects loaded (their sounds, the highlight material).
func _release() -> void:
	_hl_mat = null
	if _hl_tween:
		_hl_tween.kill()
		_hl_tween = null
	for k in Sfx._streams.keys():
		if str(k) in IX_SOUNDS:
			Sfx._streams.erase(k)


const IX_SOUNDS := ["fridge_open", "fridge_close", "fridge_alarm", "fridge_hum", "microwave_hum",
	"microwave_beep", "microwave_ding", "microwave_door", "toaster_lever", "toaster_tick", "toaster_pop",
	"toaster_launch", "tap_squeak", "tap_run", "drain_gurgle", "drawer_open", "drawer_close", "drawer_boing",
	"kettle_click", "kettle_boil", "radio_tune", "oven_open", "oven_close", "remote_click", "tv_on", "tv_off",
	"tv_static", "tv_ch1", "tv_ch2", "tv_ch3", "tv_ch4", "book_slide", "book_thud", "book_open", "book_close",
	"page_flip", "chest_open", "chest_close", "curtain_pull", "switch_click", "clock_wind", "bath_run",
	"toilet_flush", "toilet_lid", "plug_pull", "washer_spin", "item_collect", "piano_1", "piano_2", "piano_3",
	"piano_4", "piano_5", "piano_6", "piano_7", "piano_8", "fire_ignite", "fire_out", "puddle_slip",
	"paper_unroll", "kettle_whistle", "key_click", "key_wind", "key_full"]


func register(n) -> void:
	if n.id == "":
		return
	if _live.has(n.id) and is_instance_valid(_live[n.id]) and _live[n.id] != n:
		push_warning("Interact: duplicate id " + n.id)
	_live[n.id] = n
	if not _states.has(n.id):
		var d: Dictionary = n.default_state()
		if not d.is_empty():
			_states[n.id] = d.duplicate(true)
	if not n.default_contents.is_empty() and not _contents.has(n.id) and not _states.has(n.id + ".item"):
		_contents[n.id] = n.default_contents
	n._set_enabled(_enabled)
	n._apply(get_state(n.id), {}, true)


func unregister(n) -> void:
	if _live.get(n.id) == n:
		_live.erase(n.id)
	_hl_on.erase(n)


# --- requests ------------------------------------------------------------------------------------------

## A local player wants to use an object. Offline / host: applied now. Client: sent to the server.
func request(p, id: String, verb: String) -> void:
	if p == null:
		return
	if Game.is_authority():
		server_try(p.pawn, id, verb)
	else:
		_rpc_request.rpc_id(1, id, verb)


@rpc("any_peer", "reliable")
func _rpc_request(id: String, verb: String) -> void:
	if not multiplayer.is_server() or Game.match_node == null:
		return
	var p = Game.match_node.participant_for_peer(multiplayer.get_remote_sender_id())
	if p:
		server_try(p.pawn, id, verb)


## Server: validates and applies. Also used by physical triggers (a toy landing on a button).
## Returns true when it happened.
func server_try(actor, id: String, verb: String, physical := false) -> bool:
	if not Game.is_authority() or not _enabled or not (verb in VERBS):
		return false
	var n = find(id)
	if n == null or not n.enabled:
		return false
	if actor == null or not is_instance_valid(actor) or not actor.alive:
		return false
	if not physical and not dev_ignore_range and n.distance_to_actor(actor) > n.reach + SERVER_SLACK:
		return false
	if is_locked(n.lock_id()):
		n._refused(actor, "locked")
		return false
	if not n.requirement_ok(actor):
		n._refused(actor, "requires")
		return false
	if not (verb in n.verbs_now()):
		return false
	if not n.perform(verb, actor):
		return false
	interacted.emit(id, verb, actor)
	return true


## Interactables that relay to a parent id (remote buttons -> living_room.remote) call this.
func emit_interacted(id: String, verb: String, actor: Node) -> void:
	if Game.is_authority():
		interacted.emit(id, verb, actor)


# --- targeting (local players) -------------------------------------------------------------------------

## The object a local player is aiming at and close enough to use (null = none). Cached per frame.
func target_for(p) -> Object:
	if p == null or not _enabled or _live.is_empty():
		return null
	var f := Engine.get_process_frames()
	var c: Array = _target_cache.get(p.id, [-1, null])
	if int(c[0]) == f:
		return c[1] if c[1] != null and is_instance_valid(c[1]) else null
	var t = _find_target(p)
	_target_cache[p.id] = [f, t]
	return t


func _find_target(p) -> Object:
	var pawn = p.pawn
	if pawn == null or not is_instance_valid(pawn) or not pawn.alive or not pawn.is_inside_tree():
		return null
	var from: Vector3
	var dir: Vector3
	var cam := _camera_of(p)
	if cam:
		from = cam.global_position
		dir = -cam.global_basis.z
	else:
		from = pawn.view_origin()
		dir = pawn.input.aim_dir()
	var body_pos: Vector3 = pawn.global_position + Vector3.UP * 0.9
	var best = null
	var best_score := INF
	for id in _live:
		var n = _live[id]
		if not is_instance_valid(n) or not n.enabled or not n.targetable():
			continue
		var fp: Vector3 = n.focus_global()
		var d_actor: float = n.distance_to_actor(pawn)
		if d_actor > n.reach:
			continue
		var v := fp - from
		var t := v.dot(dir)
		if t < 0.2:
			continue
		var perp := (v - dir * t).length()
		var allowed: float = n.target_radius + t * 0.06
		if perp > allowed:
			continue
		var score: float = perp / allowed + d_actor / n.reach * 0.4 - n.priority
		if score < best_score:
			best_score = score
			best = n
	if best and not _visible_from(pawn, body_pos, best):
		return null
	return best


func _camera_of(p) -> Camera3D:
	var m := Game.match_node
	if m == null or p.local_index < 0:
		return null
	var v := m.view_of(p)
	if v and v.rig and v.rig.camera and not v.rig.override_enabled:
		return v.rig.camera
	return null


## Line of sight from the actor to the object (walls and furniture block; the object itself doesn't).
func _visible_from(pawn, eye: Vector3, n) -> bool:
	var fp: Vector3 = n.focus_global()
	var q := PhysicsRayQueryParameters3D.create(eye, fp, Layers.WORLD, pawn._exclude_rids())
	var hit: Dictionary = pawn.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return true
	if n.owns_collider(hit.collider):
		return true
	return (hit.position as Vector3).distance_to(fp) < n.target_radius + 0.6


## HUD text for a local player: {text, action ("interact" or ""), locked, hold (0..1)} or {} for none.
func prompt_for(p) -> Dictionary:
	var n = target_for(p)
	if n == null:
		return {}
	var pawn = p.pawn
	var lid: String = n.lock_id()
	if is_locked(lid):
		var r := lock_reason(lid)
		return {"text": tr(r) if r != "" else tr("It's stuck."), "action": "", "locked": true, "hold": 0.0, "id": n.id}
	if not n.requirement_ok(pawn):
		return {"text": tr(n.requirement_text()), "action": "", "locked": true, "hold": 0.0, "id": n.id}
	var verb: String = n.primary_verb()
	if verb == "":
		return {}
	var h: Dictionary = _holds.get(p.id, {})
	var prog := 0.0
	if str(h.get("id", "")) == n.id and float(h.get("need", 0.0)) > 0.0:
		prog = clampf(float(h.t) / float(h.need), 0.0, 1.0)
	return {"text": tr(n.prompt_text(verb)), "action": "interact", "locked": false, "hold": prog,
		"hold_needed": n.hold_time > 0.0, "id": n.id}


## The local controller presses / releases the interact button (HumanController).
## Returns true when the press was used (so a shared button doesn't also reload / possess).
func press(p, down: bool) -> bool:
	if p == null:
		return false
	var n = target_for(p)
	if not down:
		_holds.erase(p.id)
		return n != null
	if n == null:
		return false
	var lid: String = n.lock_id()
	if is_locked(lid) or not n.requirement_ok(p.pawn):
		Sfx.play_ui("ui_back", -10.0, false)
		n.wiggle()
		return true
	var verb: String = n.primary_verb()
	if verb == "":
		return true
	if n.hold_time > 0.0:
		_holds[p.id] = {"id": n.id, "t": 0.0, "need": n.hold_time, "verb": verb}
		return true
	request(p, n.id, verb)
	return true


## Hold-to-use progress (called every frame by HumanController while the button is held).
func hold_tick(p, delta: float) -> void:
	var h: Dictionary = _holds.get(p.id, {})
	if h.is_empty():
		return
	var n = target_for(p)
	if n == null or n.id != str(h.id):
		_holds.erase(p.id)
		return
	h.t = float(h.t) + delta
	if float(h.t) >= float(h.need):
		_holds.erase(p.id)
		request(p, n.id, str(h.verb))


# --- highlight (shared overlay material: reuses the effects shader, no new variant) --------------------

func highlight_material() -> StandardMaterial3D:
	if _hl_mat == null:
		_hl_mat = Mats.fx(Color(1.0, 0.88, 0.5, 0.3), true)
		_hl_mat.cull_mode = BaseMaterial3D.CULL_BACK
	return _hl_mat


## Local views tell which object each player targets (HUD, 15 Hz). Objects light up while targeted.
func set_targeted(view_key: int, n) -> void:
	var prev = null
	for k in _hl_on:
		if (_hl_on[k] as Dictionary).has(view_key):
			prev = k
			break
	if prev == n:
		return
	if prev and is_instance_valid(prev):
		(_hl_on[prev] as Dictionary).erase(view_key)
		if (_hl_on[prev] as Dictionary).is_empty():
			_hl_on.erase(prev)
			prev._highlight(false)
	elif prev:
		_hl_on.erase(prev)
	if n:
		if not _hl_on.has(n):
			_hl_on[n] = {}
			n._highlight(true)
		(_hl_on[n] as Dictionary)[view_key] = true
	_pulse(not _hl_on.is_empty())


func _pulse(on: bool) -> void:
	var m := highlight_material()
	if on and (_hl_tween == null or not _hl_tween.is_valid()):
		_hl_tween = create_tween().set_loops()
		_hl_tween.tween_property(m, "albedo_color:a", 0.42, 0.5).set_trans(Tween.TRANS_SINE)
		_hl_tween.tween_property(m, "albedo_color:a", 0.18, 0.5).set_trans(Tween.TRANS_SINE)
	elif not on and _hl_tween:
		_hl_tween.kill()
		_hl_tween = null


# --- replication ----------------------------------------------------------------------------------------

func _apply_live(id: String, s: Dictionary, old: Dictionary, instant: bool) -> void:
	var n = find(id)
	if n:
		n._apply(s, old, instant)


func _entry(id: String) -> Dictionary:
	var e := {}
	if _states.has(id):
		e["s"] = _states[id]
	if _locks.has(id):
		e["l"] = _locks[id]
	if _contents.has(id):
		e["c"] = _contents[id]
	if _requires.has(id):
		e["q"] = _requires[id]
	return e


func _send_entry(id: String) -> void:
	if Game.is_online() and multiplayer.is_server():
		_rpc_entry.rpc(id, _entry(id))


@rpc("authority", "reliable")
func _rpc_entry(id: String, e: Dictionary) -> void:
	_client_set_entry(id, e)


func _client_set_entry(id: String, e: Dictionary) -> void:
	var old := get_state(id)
	if e.has("s"):
		_states[id] = e.s
	else:
		_states.erase(id)
	if e.has("l"):
		_locks[id] = e.l
	else:
		_locks.erase(id)
	if e.has("c"):
		_contents[id] = e.c
	else:
		_contents.erase(id)
	if e.has("q"):
		_requires[id] = e.q
	else:
		_requires.erase(id)
	var n = find(id)
	if n:
		var s := get_state(id)
		if s != old:
			n._apply(s, old, false)
		n._refresh_item()


## Server: a client finished loading the match (hooked from Net._rpc_client_ready).
func send_full_to(peer: int) -> void:
	if Game.is_online() and multiplayer.is_server():
		_rpc_full.rpc_id(peer, _full())


func _send_full_all() -> void:
	if Game.is_online() and multiplayer.is_server():
		_rpc_full.rpc(_full())


func _full() -> Dictionary:
	var ids := {}
	for d in [_states, _locks, _contents, _requires]:
		for id in d:
			ids[id] = true
	var entries := {}
	for id in ids:
		entries[id] = _entry(id)
	return {"on": _enabled, "e": entries}


@rpc("authority", "reliable")
func _rpc_full(data: Dictionary) -> void:
	var entries: Dictionary = data.get("e", {})
	var known := {}
	for d in [_states, _locks, _contents, _requires]:
		for id in d:
			known[id] = true
	for id in entries:
		known[id] = true
	for id in known:
		_client_set_entry(id, entries.get(id, {}))
	set_mode_enabled(bool(data.get("on", _enabled)))


@rpc("authority", "reliable")
func _rpc_enabled(on: bool) -> void:
	set_mode_enabled(on)


# --- reveal ------------------------------------------------------------------------------------------------

func _check_reveal(id: String, s: Dictionary, old: Dictionary) -> void:
	if bool(s.get("open", false)) and not bool(old.get("open", false)):
		var item := get_contents(id)
		if item != "":
			item_revealed.emit(id, item)


## Server: a revealed item was taken (InteractItem.perform).
func collect_item(container_id: String, actor: Node) -> void:
	var item := get_contents(container_id)
	if item == "":
		return
	_contents.erase(container_id)
	_send_entry(container_id)
	set_state(container_id + ".item", {"collected": true, "item": item})
	var n = _live.get(container_id)
	if n:
		n._refresh_item()
