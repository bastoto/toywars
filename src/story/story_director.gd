class_name StoryDirector
extends Node
## The story at runtime (server / offline host side; hangs off the match as `match.story`):
## - the save (StoryState), checkpoints and autosaves;
## - quests and their objectives, read from assets/story (StoryData), advanced by game events:
##   Interact signals, possession, kills, positions, timers;
## - actions run by quests (dialogue, cutscenes, enemies, unlocks, locks, items, music, chapter end),
##   queued so scenes play one after another;
## - the named toys of the chapter, the Dimmed enemies and bosses (StoryEnemies), collectibles.
## UI lives in StoryHud (objective, compass, toasts, boss bar, titles) and DialogueBox.
## Format of the data: docs/STORY.md §14.

signal objective_changed
signal toast(text: String, kind: String)
signal chapter_title(title: String, subtitle: String)
signal boss_changed(pawn: Pawn, name: String)
signal dialogue_requested(def: Dictionary, blocking: bool)

var m: Match
var mode: GameMode
var state: StoryState
var chap: Dictionary = {}
var active: Array = []                  ## running quests: {id, def, i (objective index), t, n, started}
var hud: StoryHud
var ending := false                      ## the chapter-end sequence is playing (no gameplay HUD)
var dialogue: DialogueBox
var cutscene: StoryCutscene
var _placeholders := {}               ## id -> {sp, pos, yaw, node}: placeholders for unbuilt objects
var boss: Pawn = null
var _queue: Array = []                  ## pending actions
var _busy := 0                          ## >0 while a blocking action (scene dialogue, cutscene, title) runs
var _events: Array = []                 ## interaction events this tick: [id, verb, actor]
var _named := {}                        ## toy id -> spawner {type, xform, toy, timer} (chapter cast)
var _cast_room := {}                    ## room id -> true once its cast is spawned
var _enemies := {}                      ## tag -> Array[Pawn]
var _pickups: Array = []
var challenge_index := {}               ## free play: challenge id -> {start, title} (dormant until started)
var _hazards := {}                       ## hazard id -> StoryHazard node (set pieces; script loaded on demand)                ## StoryPickup nodes (walk-over collectibles)
var _pickup_ids := {}                   ## collectible id -> true while its pickup node exists
var _last_trooper: Pawn = null
var _checkpoint := ""                   ## marker name: respawn and save position
var _race := {}                         ## active race/timed objective state
var _save_t := 0.0
var _seen_dialogue := {}


static func of_match() -> StoryDirector:
	var mm := Game.match_node
	if mm == null:
		return null
	var s: Variant = mm.get("story")
	if s is StoryDirector:
		return s
	return mm.get_node_or_null("Story") as StoryDirector


func setup(match_node: Match, game_mode: GameMode) -> void:
	m = match_node
	mode = game_mode
	var slot := int(m.config.get("story_slot", 0))
	var st: StoryState = StoryState.current()
	if st == null or st.slot != slot:
		st = StoryState.load_slot(slot) if not bool(m.config.get("story_new", false)) else null
	if st == null:
		st = StoryState.new()
		st.slot = slot
		st.difficulty = int(m.config.get("story_difficulty", 1))
	StoryState.set_current(st)
	state = st
	StoryData.keep_only_chapter(state.chapter)   # memory: only this chapter's quests and dialogue stay parsed
	StoryVoice.clear_cache()
	# a long session must not keep everything it met: sounds of earlier chapters, orphan part meshes
	Sfx._streams.clear()
	if Settings.quality == 0:
		WorldBatch.trim_mesh_cache.call_deferred()
	chap = StoryData.chapter_for(state)
	if postgame():
		for k in ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"]:
			if not (k in state.toys_unlocked):
				state.toys_unlocked.append(k)
	_checkpoint = state.marker if state.marker != "" else str(chap.get("start", state.room + ".start"))


func house() -> Node:
	return StoryApi.house(m)


# --- places (the apartment: house markers, else the story's own room-local markers) ------------

## A room's placement in the apartment (room-local -> world).
func room_xform(room: String) -> Transform3D:
	var recs: Variant = house().get("recs")
	if recs is Dictionary and (recs as Dictionary).has(room):
		return (recs as Dictionary)[room].xform
	return Transform3D.IDENTITY


## A room-local point (story data "pos") in world space.
func local_to_world(room: String, p: Vector3) -> Vector3:
	return room_xform(room) * p


## Marker by name: the house's own markers first, then the story's (StoryMarkers, room-local).
func marker_xform(name: String) -> Transform3D:
	var room := name.get_slice(".", 0)
	var key := name.get_slice(".", 1)
	var recs: Variant = house().get("recs")
	if recs is Dictionary and (recs as Dictionary).has(room) and (((recs as Dictionary)[room].room as Dictionary).get("markers", {}) as Dictionary).has(key):
		return house().call("marker", name)
	var own: Variant = _quest_marker(name)
	if own != null:
		return room_xform(room) * (own as Transform3D)
	if StoryMarkers.has(name):
		return room_xform(room) * StoryMarkers.get_xform(name)
	push_warning("[story] unknown marker " + name)
	return Transform3D.IDENTITY


## Markers a side quest file brings ("markers": {"<room>.<name>": [x, y, z, yaw?]}, room-local), e.g. a
## challenge's checkpoints. Looked up in the running quests (and `extra`, a quest about to start).
var _marker_extra: Dictionary = {}


func _quest_marker(name: String) -> Variant:
	var defs: Array = [_marker_extra]
	for q in active:
		defs.append(q.def)
	for def: Dictionary in defs:
		var mk: Dictionary = def.get("markers", {})
		if mk.has(name):
			var v: Array = mk[name]
			var yaw := deg_to_rad(float(v[3])) if v.size() > 3 else 0.0
			return Transform3D(Basis(Vector3.UP, yaw), Vector3(float(v[0]), float(v[1]), float(v[2])))
	return null


## Puts a pawn on a marker, loading its room first (behind the house's fade).
func teleport_to(pawn: Node3D, name: String) -> void:
	var room := name.get_slice(".", 0)
	var h := house()
	var recs: Variant = h.get("recs")
	var own: bool = recs is Dictionary and (recs as Dictionary).has(room) and (((recs as Dictionary)[room].room as Dictionary).get("markers", {}) as Dictionary).has(name.get_slice(".", 1))
	h.call("teleport", pawn, name if own else room + ".spawn")
	if not own:
		var xf := marker_xform(name)
		var to := Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y), xf.origin + Vector3.UP * 0.2)
		if pawn.has_method("teleport_to"):
			pawn.call("teleport_to", to)   # (a jump: a plain transform change sweeps a pawn through the props around it)
		else:
			pawn.global_transform = to   # physics-ok: not a pawn
		if pawn is CharacterBody3D:
			(pawn as CharacterBody3D).velocity = Vector3.ZERO
		pawn.reset_physics_interpolation()


func ia() -> Node:
	return StoryApi.interact()


## Called by ModeStory after the participants and toys exist.
func start() -> void:
	var ix := ia()
	if ix.has_method("set_mode_enabled"):
		ix.call("set_mode_enabled", true)
	if not state.interact.is_empty() and ix.has_method("import_state"):
		ix.call("import_state", state.interact)
	ix.connect("interacted", _on_interacted)
	ix.connect("item_revealed", _on_item_revealed)
	var h := house()
	h.connect("room_entered", _on_room_entered)
	h.connect("room_loaded", _on_room_loaded)
	h.connect("room_unloaded", _on_room_unloaded)
	_build_ui()
	# the saved / chapter start position (loads its room)
	var hp := hero()
	if hp and hp.pawn:
		teleport_to(hp.pawn, _checkpoint)
	_spawn_cast_loaded()
	_place_collectibles()
	_setup_stub_spots()
	_build_camp()
	# resume the chapter: running quests from the save, or the chapter's first quest
	var any := false
	for qid in state.quests:
		var q: Dictionary = state.quests[qid]
		if str(q.get("status", "")) == "active":
			if _expired(StoryData.quest(str(qid))):
				q.status = "missed" # a side quest of the week's earlier days: its toys have moved on
				continue
			if postgame() and bool(StoryData.quest(str(qid)).get("challenge", false)):
				q.status = "dormant" # free play: challenges wake only when started
				continue
			_resume_quest(str(qid), int(q.get("obj", 0)))
			if bool(StoryData.quest(str(qid)).get("main", false)):
				any = true
	if not any:
		_enqueue([{"do": "title"}])
		for a in chap.get("on_start", []):
			_enqueue([a])
		var first := str(chap.get("first_quest", ""))
		if first != "":
			_enqueue([{"do": "start_quest", "id": first}])
	# chapter-wide locks/contents (re-applied on every load; the Interact registry keeps opened states)
	for a in chap.get("setup", []):
		_run_action(a)
	_offer_side_quests()
	print("[story] chapter %d '%s' slot %d room %s" % [state.chapter, chap.get("title", "?"), state.slot, state.room])


## Placeholders (StoryPlaceholder: minimal real Interactables) for the objects of the chapter's
## "stub_spots" the interact lane hasn't built yet; freed once the real object exists.
func _setup_stub_spots() -> void:
	for sp in _all_list("stub_spots") + _all_list("spots") + _challenge_spots():
		if _placeholders.has(str(sp.id)):
			continue
		var sroom := str(sp.get("room", str(sp.id).get_slice(".", 0)))
		if sp.has("marker"):
			sroom = str(sp.marker).get_slice(".", 0)
		var pos := marker_pos(str(sp.get("marker", ""))) + room_xform(sroom).basis * MapBuilder.v3(sp.get("offset"), Vector3.ZERO) if sp.has("marker") else local_to_world(sroom, MapBuilder.v3(sp.get("pos"), Vector3.ZERO))
		var yaw := room_xform(sroom).basis.get_euler().y + deg_to_rad(float(sp.get("rot", 0.0)))
		_placeholders[str(sp.id)] = {"sp": sp, "pos": pos, "yaw": yaw, "node": null}
	_refresh_placeholders()


## A placeholder exists only while no real object has that id.
func _refresh_placeholders() -> void:
	var ix := ia()
	for id in _placeholders:
		var ph: Dictionary = _placeholders[id]
		var real: Variant = ix.call("find", id)
		var node: Variant = ph.node
		if node != null and is_instance_valid(node):
			if real != null and real != node:
				(node as Node).queue_free()
				ph.node = null
			continue
		if real == null:
			var n := StoryPlaceholder.make(ph.sp, ph.pos, ph.yaw)
			m.world_root.add_child(n)
			ph.node = n


## Side quests open by themselves once their chapter (and the main quest named in "after") is reached,
## in their own room (single-room maps) or anywhere on the apartment.
func _offer_side_quests() -> void:
	var room := str(house().call("room_of", Vector3.ZERO))
	for q in StoryData.side_quests():
		var id := str(q.id)
		var pg := postgame()
		var missed := str(state.quests.get(id, {}).get("status", "")) in ["missed", "dormant"]
		if (state.quests.has(id) and not (pg and missed)) or str(q.get("auto", "")) != "chapter" or _expired(q):
			continue
		if not pg and (int(q.get("chapter", 99)) > state.chapter or bool(q.get("postgame", false))):
			continue # later chapters' quests wait; "postgame": true ones open only after THE END
		if pg and bool(q.get("challenge", false)):
			# free play: challenges sleep until started (journal Retry / their start spot), one at a time
			if not challenge_index.has(id):
				challenge_index[id] = {"start": str(q.get("start", "")), "title": str(q.get("title", id))}
			continue
		if str(q.get("room", "")) not in ["", room] and m.get("house") == null:
			continue
		var after := str(q.get("after", ""))
		if after != "" and str(state.quests.get(after, {}).get("status", "")) != "done":
			continue
		_start_quest(id)
	if postgame():
		_setup_stub_spots.call_deferred() # the challenges' start spots
	# only the running side quests stay parsed (27+ files, other lanes add more)
	var running: Array = []
	for aq in active:
		running.append(str(aq.id))
	StoryData.keep_side(running)


func _build_ui() -> void:
	if m.views.is_empty():
		return
	var v: PlayerView = m.views[0]
	hud = StoryHud.new()
	hud.director = self
	hud.participant = v.participant
	v.add_child(hud)
	dialogue = DialogueBox.new()
	dialogue.director = self
	v.add_child(dialogue)
	cutscene = StoryCutscene.new()
	cutscene.director = self
	cutscene.view = v
	add_child(cutscene)


# --- the hero ---------------------------------------------------------------------------------

func hero() -> Participant:
	for p in m.participants:
		if not p.is_bot and p.team == 0:
			return p
	return null


func hero_pawn() -> Pawn:
	var p := hero()
	return p.pawn if p and p.pawn and is_instance_valid(p.pawn) and p.pawn.alive else null


func set_humans(on: bool) -> void:
	for p in m.local_participants():
		if p.controller is HumanController:
			(p.controller as HumanController).enabled = on


# --- loop ---------------------------------------------------------------------------------------

func tick(delta: float) -> void:
	state.play_time += delta
	_track_respawn()
	_collect_pickups()
	_tick_enemies()
	if _rings != null and is_instance_valid(_rings):
		_rings.visible = not ((cutscene != null and cutscene._i >= 0) or ending) # no hoops over a cutscene
	if _busy <= 0:
		_drain_queue()
	if _busy <= 0:
		for q in active.duplicate():
			_tick_quest(q, delta)
		_events.clear() # kept while busy: an interaction that starts a busy action (a climb) still counts
	elif _events.size() > 64:
		_events = _events.slice(-64)
	_save_t += delta
	if _save_t > 90.0:
		_save_t = 0.0
		save_now()


func _track_respawn() -> void:
	var p := hero()
	if p == null:
		return
	if p.trooper and p.trooper != _last_trooper and is_instance_valid(p.trooper):
		var first := _last_trooper == null
		_last_trooper = p.trooper
		if not first:
			# back at the last checkpoint after a knock-out
			teleport_to(p.trooper, _checkpoint)
			toast_msg("Back at the checkpoint", "info")


# --- quests -------------------------------------------------------------------------------------

func _start_quest(id: String) -> void:
	var def := StoryData.quest(id)
	if def.is_empty():
		push_warning("[story] unknown quest " + id)
		return
	if state.quests.has(id) and str(state.quests[id].get("status", "")) == "done":
		return
	state.quests[id] = {"status": "active", "obj": 0}
	var q := {"id": id, "def": def, "i": 0, "t": 0.0, "n": 0, "started": false}
	active.append(q)
	if def.has("toys") or def.has("spots"):
		_side_extras_changed.call_deferred()
	if bool(def.get("main", false)) or def.has("title"):
		toast_msg(str(def.get("title", "")), "quest" if bool(def.get("main", false)) else "side")
	for a in def.get("on_start", []):
		_enqueue([a])
	objective_changed.emit()


func _resume_quest(id: String, obj_i: int) -> void:
	var def := StoryData.quest(id)
	if def.is_empty():
		return
	var q := {"id": id, "def": def, "i": obj_i, "t": 0.0, "n": 0, "started": false}
	active.append(q)
	if def.has("toys") or def.has("spots"):
		_side_extras_changed.call_deferred()
	objective_changed.emit()


func current_objective(q: Dictionary) -> Dictionary:
	var objs: Array = q.def.get("objectives", [])
	return objs[q.i] if q.i < objs.size() else {}


## The main quest's current objective (HUD): {quest, obj} or {}.
func tracked() -> Dictionary:
	for q in active:
		if bool(q.def.get("main", false)):
			return {"quest": q, "obj": current_objective(q)}
	var pw := hero_pawn()
	var room := str(house().call("room_of", pw.global_position)) if pw else ""
	for q in active:
		if room == "" or str(q.def.get("room", "")) in ["", room]:
			return {"quest": q, "obj": current_objective(q)}
	return {}


func _tick_quest(q: Dictionary, delta: float) -> void:
	var o := current_objective(q)
	if o.is_empty():
		_finish_quest(q)
		return
	if not q.started:
		q.started = true
		q.t = 0.0
		q.n = 0
		_on_objective_start(q, o)
		if _busy > 0:
			return
	q.t += delta
	q.el = float(q.get("el", 0.0)) + delta # the quest's own clock (challenge medals by quest time)
	if _objective_done(q, o, delta):
		_advance(q, o)


func _on_objective_start(q: Dictionary, o: Dictionary) -> void:
	for a in o.get("on_start", []):
		_enqueue([a])
	_drain_queue()
	match str(o.get("type", "")):
		"race", "timed":
			# each quest keeps its own race state (q.race); _race is the one shown (rings, HUD clock)
			q.race = {"q": q.id, "left": float(o.get("time", 30.0)), "cp": 0}
			_race = q.race
			_spawn_rings(o.get("checkpoints", []), float(o.get("radius", 7.0)))
		"talk":
			_enqueue([{"do": "dialogue", "id": str(o.get("dialogue", "")), "scene": true}])
			_drain_queue()
		"cutscene":
			_enqueue([{"do": "cutscene", "id": str(o.get("cutscene", ""))}])
			_drain_queue()
		"defeat":
			_respawn_lost(q, o)
	if o.has("checkpoint"):
		_checkpoint = str(o.checkpoint)
	objective_changed.emit()


## Enemies are not saved: a save made between a fight's spawn (an earlier objective of the quest) and its
## "defeat" objective came back with nobody to calm, and the objective could never finish. When this
## session never spawned the tag, re-run the quest's last earlier spawn of it (unshielded if the quest
## already opened its shield).
func _respawn_lost(q: Dictionary, o: Dictionary) -> void:
	var tag := str(o.get("tag", ""))
	if tag == "" or _enemies.has(tag):
		return
	for a in o.get("on_start", []):
		if str(a.get("do", "")) == "spawn_enemy" and str(a.get("tag", "")) == tag:
			return # this objective spawns its own
	var objs: Array = q.def.get("objectives", [])
	var last := {}
	var opened := false
	for i in mini(int(q.i), objs.size()):
		var prev: Dictionary = objs[i]
		var acts: Array = (prev.get("on_start", []) as Array) + (prev.get("on_done", []) as Array)
		for w in prev.get("waves", []):
			if (w as Dictionary).has("kind"):
				acts.append(w)
		for a in acts:
			if str(a.get("tag", "")) != tag:
				continue
			if str(a.get("do", "spawn_enemy")) == "spawn_enemy":
				last = a
			elif str(a.get("do", "")) == "unshield":
				opened = true
	if last.is_empty():
		return
	var s: Dictionary = last.duplicate()
	s["do"] = "spawn_enemy"
	if opened:
		s.erase("shielded")
	_enqueue([s])
	_drain_queue()


func _advance(q: Dictionary, o: Dictionary) -> void:
	var qr: Dictionary = q.get("race", {})
	if str(o.get("type", "")) in ["race", "timed"] and qr.has("el"):
		q.result_t = float(q.get("result_t", 0.0)) + float(qr.el)
	q.erase("race")
	if str(_race.get("q", q.id)) == str(q.id):
		# only this quest's race: another quest moving on (a side quest's goto on the way) must not wipe it
		_race = {}
		_clear_rings()
	for a in o.get("on_done", []):
		_enqueue([a])
	q.i += 1
	q.started = false
	state.quests[q.id] = {"status": "active", "obj": q.i}
	if bool(o.get("save", false)):
		save_now()
	if q.i >= (q.def.get("objectives", []) as Array).size():
		_finish_quest(q)
	else:
		Sfx.play_ui("flag_return", -8.0, false)
	objective_changed.emit()


func _finish_quest(q: Dictionary) -> void:
	active.erase(q)
	if q.def.has("medals"):
		_award_medal(q)
		_setup_stub_spots.call_deferred() # the "try again" spot at its start
	state.quests[q.id] = {"status": "done", "obj": q.i}
	if q.def.has("title"):
		toast_msg(str(q.def.title), "done")
	Game.music.sting("lead")
	_offer_side_quests.call_deferred()
	for a in q.def.get("on_done", []):
		_enqueue([a])
	save_now()
	objective_changed.emit()


func _objective_done(q: Dictionary, o: Dictionary, delta: float) -> bool:
	var pw := hero_pawn()
	match str(o.get("type", "")):
		"goto":
			if pw != null and o.has("kind") and pw.kind != str(o.kind):
				return false
			if pw != null and o.has("toy"):
				return _near_toy(pw, str(o.toy), float(o.get("radius", 8.0)))
			return pw != null and _near(pw, str(o.get("marker", "")), float(o.get("radius", 5.0)))
		"collected":
			return (state.collectibles.get(str(o.get("cat", "soldier")), []) as Array).size() >= int(o.get("count", 1))
		"interact":
			for e in _events:
				if _matches_id(str(e[0]), str(o.get("target", ""))) and (not o.has("verb") or str(e[1]) == str(o.verb)):
					if not o.has("kind") or (e[2] is Pawn and (e[2] as Pawn).kind == str(o.kind)):
						return true
			return false
		"state":
			var s: Dictionary = ia().call("get_state", str(o.get("target", "")))
			return _compare(s.get(str(o.get("key", "open")), null), str(o.get("op", "==")), o.get("value", true))
		"collect", "have":
			return has_item(str(o.get("item", "")), int(o.get("count", 1)))
		"deliver":
			if not has_item(str(o.get("item", ""))) or pw == null:
				return false
			if _near(pw, str(o.get("marker", "")), float(o.get("radius", 5.0))) or _near_toy(pw, str(o.get("toy", "")), float(o.get("radius", 5.0))):
				if bool(o.get("consume", true)):
					take_item(str(o.item))
				return true
			return false
		"possess":
			return pw != null and pw.is_toy and (str(o.get("kind", "")) == "" or pw.kind == str(o.kind)) \
				and (str(o.get("toy", "")) == "" or pw == named_toy(str(o.toy)))
		"unpossess":
			return pw != null and not pw.is_toy
		"defeat":
			var tag := str(o.get("tag", ""))
			# boss phases: [{below: health ratio, do: [actions]}], each fires once
			var phases: Array = o.get("phases", [])
			if int(q.n) < phases.size() and _enemies.has(tag) and not (_enemies[tag] as Array).is_empty():
				var b0: Pawn = (_enemies[tag] as Array)[0]
				if is_instance_valid(b0) and b0.health_ratio() < float(phases[int(q.n)].get("below", 0.5)):
					_enqueue(phases[int(q.n)].get("do", []))
					q.n = int(q.n) + 1
			return _enemies.has(tag) and (_enemies[tag] as Array).is_empty() and q.t > 0.5
		"race", "timed":
			return _tick_race(q, o, delta)
		"survive":
			_tick_waves(q, o)
			return q.t >= float(o.get("time", 30.0))
		"sequence":
			var want: Array = o.get("targets", [])
			for e in _events:
				var got := str(e[0])
				if not (got in want):
					continue
				if got == str(want[int(q.n)]):
					q.n = int(q.n) + 1
					if int(q.n) >= want.size():
						return true
				else:
					q.n = 1 if got == str(want[0]) else 0
					if bool(o.get("buzz", true)):
						Sfx.play_ui("ui_back", -8.0, false)
			return false
		"stealth":
			if pw == null:
				return false
			# dark rooms hide you: the hall light off halves how far the patrols see
			var seen_r := float(o.get("detect", 16.0)) * (0.5 if bool(state.flags.get("lights_off", false)) else 1.0)
			if _spotted(pw, str(o.get("tag", "")), seen_r):
				toast_msg(str(o.get("fail", "Spotted! Back to the shadows.")), "fail")
				Sfx.play_ui("flag_drop", -4.0, false)
				teleport_to(pw, _checkpoint)
				return false
			return _near(pw, str(o.get("marker", "")), float(o.get("radius", 6.0)))
		"evade":
			# a set piece: reach the marker while the hazard roams; caught in the open -> back to the checkpoint
			if pw == null:
				return false
			var hz: Variant = _hazards.get(str(o.get("hazard", "")))
			if hz != null and is_instance_valid(hz) and (hz as Node).call("catches", pw.global_position):
				var safe := false
				for hm in o.get("hides", []):
					if _near(pw, str(hm), float(o.get("hide_radius", 6.0))):
						safe = true
				if not safe:
					toast_msg(str(o.get("fail", "Caught in the open! Back to cover.")), "fail")
					Sfx.play_ui("flag_drop", -4.0, false)
					teleport_to(pw, _checkpoint)
					return false
			if o.has("kind") and pw.kind != str(o.kind):
				return false
			return _near(pw, str(o.get("marker", "")), float(o.get("radius", 6.0)))
		"wait":
			return q.t >= float(o.get("time", 1.0))
		"talk", "cutscene":
			return q.t > 0.05
		"flag":
			return _compare(state.flags.get(str(o.get("flag", "")), false), str(o.get("op", "==")), o.get("value", true))
		"room":
			return house().call("room_of", pw.global_position) == str(o.get("room", "")) if pw else false
		"chapter_end":
			return true
	return false


## Survive objectives may bring waves: [{at: s, kind, marker, count, tag}].
func _tick_waves(q: Dictionary, o: Dictionary) -> void:
	var waves: Array = o.get("waves", [])
	while int(q.n) < waves.size() and float(q.t) >= float(waves[int(q.n)].get("at", 0.0)):
		var w: Dictionary = (waves[int(q.n)] as Dictionary).duplicate()
		if w.has("do"):
			_enqueue(w.do) # a beat in the middle of the fight (lights out, a line...)
		else:
			w["do"] = "spawn_enemy"
			StoryEnemies.spawn(self, w)
		q.n = int(q.n) + 1


## A Dimmed toy of this tag (any if "") close by that is hunting the hero = spotted.
func _spotted(pw: Pawn, tag: String, r: float) -> bool:
	for t in _enemies:
		if tag != "" and t != tag:
			continue
		for e in _enemies[t]:
			var en := e as Pawn
			if not is_instance_valid(en) or en.global_position.distance_to(pw.global_position) > r:
				continue
			var p := en.participant
			if p and p.controller is BotController and (p.controller as BotController)._target == pw:
				return true
	return false


func _tick_race(q: Dictionary, o: Dictionary, delta: float) -> bool:
	var pw := hero_pawn()
	if not q.has("race") or pw == null:
		return false
	var r: Dictionary = q.race
	if bool(o.get("needs_toy", true)) and o.has("kind") and pw.kind != str(o.kind):
		return false # the clock starts once you're in the right toy
	var shown := is_same(_race, r)
	if not shown and str(_race.get("q", "")) == "":
		_race = r # nobody else's race on screen: show this one
		_spawn_rings(o.get("checkpoints", []), float(o.get("radius", 7.0)))
		shown = true
	r.left = float(r.left) - delta
	r.el = float(r.get("el", 0.0)) + delta # challenge medals: the run's time
	var cps: Array = o.get("checkpoints", [])
	var cp := int(r.cp)
	if cp < cps.size() and _near(pw, str(cps[cp]), float(o.get("radius", 7.0))):
		r.cp = cp + 1
		if shown:
			_ring_passed(cp)
		Sfx.play_ui("flag_take", -6.0, false)
		if int(r.cp) < cps.size():
			r.left = float(r.left) + float(o.get("bonus", 0.0))
	if int(r.cp) >= cps.size():
		return true
	if float(r.left) <= 0.0:
		toast_msg(str(o.get("fail", "Too slow! Try again.")), "fail")
		Sfx.play_ui("vo_you_lose", -8.0, false)
		q.race = {"q": q.id, "left": float(o.get("time", 30.0)), "cp": 0}
		_race = q.race
		_spawn_rings(cps, float(o.get("radius", 7.0)))
		for a in o.get("on_fail", []):
			_enqueue([a])
	return false


var _rings: Node3D


## Glowing hoops at a race's checkpoints, standing upright, facing along the route.
func _spawn_rings(cps: Array, r: float) -> void:
	_clear_rings()
	_rings = Node3D.new()
	_rings.name = "RaceRings"
	m.fx_root.add_child(_rings)
	var mat := Mats.emissive(Color(1.0, 0.75, 0.25), 1.8)
	for i in cps.size():
		var p := marker_pos(str(cps[i]))
		var nxt := marker_pos(str(cps[i + 1])) if i + 1 < cps.size() else p + (p - marker_pos(str(cps[i - 1]))) if i > 0 else p + Vector3.FORWARD
		var dir := Vector3(nxt.x - p.x, 0, nxt.z - p.z).normalized()
		var hoop := MeshGen.torus(r * 0.62, r * 0.72, mat, Vector3.ZERO, _rings)
		hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hoop.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5), p + Vector3.UP * r * 0.7)
		hoop.name = "Ring%d" % i


func _ring_passed(i: int) -> void:
	if _rings and _rings.has_node("Ring%d" % i):
		var hoop := _rings.get_node("Ring%d" % i) as Node3D
		Fx.burst(hoop.global_position, Color(1.0, 0.8, 0.3), 1.0, false)
		hoop.visible = false


func _clear_rings() -> void:
	if _rings and is_instance_valid(_rings):
		_rings.queue_free()
	_rings = null


## Timer / checkpoint info for the HUD: {left, cp, n, next_marker} or {}.
func race_info() -> Dictionary:
	if _race.is_empty():
		return {}
	var t := tracked()
	if t.is_empty() or str(_race.get("q", "")) != str((t.quest as Dictionary).get("id", "")):
		return {} # another quest's race (a challenge waiting for its toy) is not this objective's clock
	var o: Dictionary = t.get("obj", {})
	var cps: Array = o.get("checkpoints", [])
	return {"left": _race.left, "cp": _race.cp, "n": cps.size(), "next": str(cps[int(_race.cp)]) if int(_race.cp) < cps.size() else ""}


## The world point the HUD should guide to for an objective (marker, toy, object) or null.
func objective_target(o: Dictionary) -> Variant:
	if o.is_empty():
		return null
	if not _race.is_empty():
		var ri := race_info()
		if str(ri.get("next", "")) != "":
			return marker_pos(str(ri.next))
	if o.has("toy"):
		var t := named_toy(str(o.toy))
		if t:
			return t.global_position + Vector3.UP * 2.0
	if str(o.get("type", "")) == "defeat":
		var list: Array = _enemies.get(str(o.get("tag", "")), [])
		if not list.is_empty() and is_instance_valid(list[0]):
			return (list[0] as Pawn).global_position + Vector3.UP * 3.0
	if o.has("marker") and str(o.marker) != "":
		return marker_pos(str(o.marker))
	if o.has("target"):
		# the object itself (real Interactable or placeholder), wherever its room put it
		var n: Variant = ia().call("find", str(o.target))
		if n is Node3D and is_instance_valid(n):
			return (n as Node3D).global_position + Vector3.UP * 1.5
	return null


func _matches_id(got: String, want: String) -> bool:
	if want.ends_with("*"):
		return got.begins_with(want.trim_suffix("*"))
	return got == want


func _compare(a: Variant, op: String, b: Variant) -> bool:
	if a == null:
		return false
	match op:
		">=": return float(a) >= float(b)
		"<=": return float(a) <= float(b)
		">": return float(a) > float(b)
		"<": return float(a) < float(b)
		"!=": return a != b
	return a == b


func marker_pos(name: String) -> Vector3:
	return marker_xform(name).origin


func _near(pw: Pawn, marker: String, r: float) -> bool:
	if marker == "":
		return false
	return pw.global_position.distance_to(marker_pos(marker)) < r


func _near_toy(pw: Pawn, toy_id: String, r: float) -> bool:
	var t := named_toy(toy_id)
	return t != null and pw.global_position.distance_to(t.global_position) < r


# --- events -------------------------------------------------------------------------------------

func _on_interacted(id: String, verb: String, actor: Node) -> void:
	_events.append([id, verb, actor])
	# items revealed in containers are collected through "<container>.item"
	if id.ends_with(".item") and verb in ["collect", "pick_up"]:
		var cont := id.trim_suffix(".item")
		var item := str(state.flags.get("contents:" + cont, ""))
		if item != "":
			state.flags.erase("contents:" + cont)
			_got_item(item)
	if id.contains(".retry_") and _placeholders.has(id):
		retry_challenge.call_deferred(str(_placeholders[id].sp.get("retry", "")))
	for hooks: Dictionary in [chap.get("on_interact", {})] + _side_dicts("on_interact"):
		if hooks.has(id):
			for a in hooks[id]:
				_enqueue([a])


func _on_item_revealed(container_id: String, item_id: String) -> void:
	state.flags["contents:" + container_id] = item_id
	_events.append([container_id, "reveal", null])


func _on_room_entered(p: Participant, room_id: String) -> void:
	if p != hero():
		return
	state.room = room_id
	save_now()


# --- items and collectibles ------------------------------------------------------------------

func has_item(id: String, count := 1) -> bool:
	return int(state.inventory.get(id, 0)) >= count


func take_item(id: String) -> void:
	var n := int(state.inventory.get(id, 0)) - 1
	if n <= 0:
		state.inventory.erase(id)
	else:
		state.inventory[id] = n


func item_missing_text(id: String) -> String:
	return tr("Needs: %s") % tr(str(StoryData.item(id).get("name", id)))


## item ids "gear:<id>" / "soldier:<id>" / "sticker:<id>" are collectibles; the rest go in the bag.
func _got_item(item: String) -> void:
	if item.contains(":"):
		_collect(item.get_slice(":", 0), item.get_slice(":", 1))
		return
	state.inventory[item] = int(state.inventory.get(item, 0)) + 1
	var nm := str(StoryData.item(item).get("name", item))
	toast_msg(tr("Got: %s") % tr(nm), "item")
	Sfx.play_ui("flag_take", -4.0, false)
	objective_changed.emit()


func _collect(cat: String, cid: String) -> void:
	var list: Array = state.collectibles.get(cat, [])
	if cid in list:
		return
	list.append(cid)
	state.collectibles[cat] = list
	var total := (StoryData.collectibles().get(cat, []) as Array).size()
	var label: String = str({"soldier": "Lost soldier", "gear": "Watch part", "sticker": "Noa's sticker", "page": "Grandpa's journal page"}.get(cat, cat))
	toast_msg("%s  %d / %d" % [tr(label), list.size(), total], "collect")
	if list.size() == 1:
		# the first find of a kind explains what it is (once)
		_enqueue([{"do": "dialogue", "id": "first_" + cat}])
	if cat == "soldier":
		_build_camp.call_deferred()
	Sfx.play_ui("sparkle", -6.0, false)
	# watch parts and journal pages carry Grandpa's words
	var room := ""
	for c in StoryData.collectibles().get(cat, []):
		if str(c.get("id", "")) == cid:
			room = str(c.get("room", ""))
			if c.has("note"):
				_enqueue([{"do": "note", "text": str(c.note), "who": "jules"}])
	_check_room_set(room)
	save_now()


## Every find of a room collected: a set reward (a toast, a sting, a star on the journal map, and the
## room's set prize from collectibles.json "sets": {room: "cat:id"}).
func _check_room_set(room: String) -> void:
	if room == "" or state.flags.has("set_done:" + room):
		return
	var all := StoryData.collectibles()
	for cat in all:
		if not (all[cat] is Array):
			continue
		for c in all[cat]:
			if str(c.get("room", "")) == room and not (str(c.get("id", "")) in (state.collectibles.get(cat, []) as Array)):
				return
	state.flags["set_done:" + room] = true
	toast_msg(tr("Every find in the %s!") % tr(MapLibrary.display_name(room) if room != "hallway" else "Hallway"), "unlock")
	Game.music.sting("victory", false)
	var prize := str((all.get("sets", {}) as Dictionary).get(room, ""))
	if prize != "":
		_got_item.call_deferred(prize)


func _place_collectibles() -> void:
	var all := StoryData.collectibles()
	for cat in all:
		if not (all[cat] is Array):
			continue # "sets" (room prizes) is not a category
		for c in all[cat]:
			var cid := str(c.get("id", ""))
			if cid in (state.collectibles.get(cat, []) as Array) or bool(c.get("reward", false)):
				continue
			if bool(c.get("postgame", false)) and not postgame():
				continue # hidden for free play after THE END
			if c.has("container"):
				ia().call("set_contents", str(c.container), "%s:%s" % [cat, cid])
				continue
			var room := str(c.get("room", ""))
			if room != "" and not bool(house().call("is_loaded", room)):
				continue # placed when its room loads (memory: no nodes for rooms you are not in)
			if _pickup_ids.has(cid):
				continue
			_pickup_ids[cid] = true
			var pk := StoryPickup.new()
			pk.cat = str(cat)
			pk.cid = cid
			var pos := local_to_world(room, MapBuilder.v3(c.get("pos"), Vector3.ZERO))
			if c.has("marker"):
				pos = marker_pos(str(c.marker)) + room_xform(room).basis * MapBuilder.v3(c.get("pos"), Vector3.ZERO)
			pk.position = pos
			pk.set_meta("room", room)
			m.world_root.add_child(pk)
			_pickups.append(pk)


## Base camp (bedroom toy chest): every lost soldier brought home stands there in rows, saluting.
func _build_camp() -> void:
	var h := house()
	if not bool(h.call("is_loaded", "bedroom")) or not state.flags.has("camp"):
		return
	var old := m.world_root.get_node_or_null("StoryCamp")
	if old:
		old.queue_free()
	var n := (state.collectibles.get("soldier", []) as Array).size()
	if n == 0:
		return
	var camp := Node3D.new()
	camp.name = "StoryCamp"
	m.world_root.add_child(camp)
	camp.global_transform = marker_xform("bedroom.camp")
	for i in n:
		var s := Node3D.new()
		s.position = Vector3(-4.0 + (i % 8) * 2.4, 0, -1.0 - (i / 8) * 2.6)
		s.rotation.y = PI
		s.scale = Vector3.ONE * 1.6
		camp.add_child(s)
		PickupLooks.build("soldier", s)
		s.position.y = 0.75


func _collect_pickups() -> void:
	var pw := hero_pawn()
	if pw == null:
		return
	for pk in _pickups.duplicate():
		if not is_instance_valid(pk):
			_pickups.erase(pk)
			continue
		if pw.global_position.distance_to(pk.global_position) < (2.2 if not pw.is_toy else 4.0):
			_pickups.erase(pk)
			pk.collect()
			_collect(pk.cat, pk.cid)


func pickups() -> Array:
	return _pickups


# --- named toys, enemies -----------------------------------------------------------------------

# --- challenges (side quests with "medals") -------------------------------------------------------------

const MEDALS := ["gold", "silver", "bronze"]
const MEDAL_STING := {"gold": "victory", "silver": "flag_captured", "bronze": "lead", "": "draw"}


## Medal for a result: times (race / timed objectives, seconds) are better when lower, scores when higher.
static func medal_for(medals: Dictionary, result: float, by_time: bool) -> String:
	for md in MEDALS:
		if medals.has(md) and ((result <= float(medals[md])) if by_time else (result >= float(medals[md]))):
			return md
	return ""


static func medal_rank(md: String) -> int:
	return MEDALS.find(md) if md in MEDALS else 3


## A finished challenge: its result, medal, best, all saved under state.flags["challenges"][id].
func _award_medal(q: Dictionary) -> void:
	var medals: Dictionary = q.def.medals
	var unit := str(medals.get("unit", medals.get("by", "")))
	var by_time := q.has("result_t") or unit in ["time", "seconds", "s"]
	if unit in ["score", "points"]:
		by_time = false
	# time: the race / timed objectives' run time, else the quest's own time from start to done
	var result := (float(q.result_t) if q.has("result_t") else float(q.get("el", 0.0))) if by_time else float(q.get("score", 0))
	var md := medal_for(medals, result, by_time)
	var all: Dictionary = state.flags.get("challenges", {})
	var rec: Dictionary = all.get(str(q.id), {})
	var had := rec.has("best")
	var better := not had or ((result < float(rec["best"])) if by_time else (result > float(rec["best"])))
	if better:
		rec["best"] = result
	if medal_rank(md) < medal_rank(str(rec.get("medal", ""))) or not rec.has("medal"):
		rec["medal"] = md
	rec["by"] = "time" if by_time else "score"
	rec["tries"] = int(rec.get("tries", 0)) + 1
	all[str(q.id)] = rec
	state.flags["challenges"] = all
	var shown := result_text(result, by_time)
	var names := {"gold": tr("Gold medal!"), "silver": tr("Silver medal!"), "bronze": tr("Bronze medal!"), "": tr("No medal this time")}
	toast_msg("%s  %s%s" % [names[md], shown, ("  " + tr("New best!")) if better and had else ""], "medal")
	Game.music.sting(str(MEDAL_STING[md]), false)


static func result_text(v: float, by_time: bool) -> String:
	return ("%.1f s" % v) if by_time else str(int(v))


## Starts a challenge again (journal button, the "retry" spot at its start, or a "retry" action):
## back to its start marker, first objective.
func retry_challenge(id: String) -> void:
	var def := StoryData.quest(id)
	if def.is_empty() or not def.has("medals"):
		return
	for q in active.duplicate():
		if str(q.id) == id or (bool(q.def.get("challenge", false)) and postgame()):
			active.erase(q) # free play: one challenge awake at a time, the others go back to sleep
			state.quests.erase(str(q.id))
	state.quests.erase(id)
	_race = {}
	_clear_rings()
	if def.has("start"):
		var pw := hero_pawn()
		if pw:
			_marker_extra = def
			teleport_to(pw, str(def.start))
			_marker_extra = {}
	_start_quest(id)


## A "Try again" spot at the start of every challenge already played (needs the challenge's "start" marker).
func _challenge_spots() -> Array:
	var out: Array = []
	if postgame():
		for cid in challenge_index:
			var info: Dictionary = challenge_index[cid]
			if str(info.start) == "" or str(state.quests.get(cid, {}).get("status", "")) == "active":
				continue
			out.append({"id": str(info.start).get_slice(".", 0) + ".retry_" + str(cid), "marker": str(info.start), "offset": [0, 0, 3],
				"verb": "use", "prompt": tr("Start: %s") % tr(str(info.title)), "reach": 6.0, "retry": str(cid)})
		return out
	for id in (state.flags.get("challenges", {}) as Dictionary):
		if str(state.quests.get(id, {}).get("status", "")) != "done":
			continue
		var def := StoryData.quest(str(id))
		if def.has("start"):
			var room := str(def.start).get_slice(".", 0)
			out.append({"id": room + ".retry_" + str(id), "marker": str(def.start), "offset": [0, 0, 3], "verb": "use",
				"prompt": tr("Try again: %s") % tr(str(def.get("title", id))), "reach": 6.0, "retry": str(id)})
	return out


## A side quest with "until": N is only open up to chapter N (its toys would cost memory later on).
## In the post-game nothing expires: every side quest, secret and challenge is open again.
func _expired(def: Dictionary) -> bool:
	if postgame():
		# free play: everything reopens except the ability secrets that bring a second copy of a friend
		# ("until" + "toys"): the reunion already puts every friend in the apartment (memory on Low)
		return def.has("until") and def.has("toys")
	return int(def.get("until", 99)) < state.chapter


## Free play after THE END (state flag story_done): the post-game chapter data, everything open.
func postgame() -> bool:
	return bool(state.flag("story_done"))


## A list from the chapter plus every running side quest ("toys", "spots"...): side quests bring their own
## friends and placeholders into the rooms they use (revisits with later toys).
func _all_list(key: String) -> Array:
	var out: Array = (chap.get(key, []) as Array).duplicate()
	for q in active:
		if not bool(q.def.get("main", false)):
			out.append_array(q.def.get(key, []))
	return out


func _side_dicts(key: String) -> Array:
	var out: Array = []
	for q in active:
		if not bool(q.def.get("main", false)) and q.def.has(key):
			out.append(q.def[key])
	return out


## The chapter's named cast appears room by room, when its room is loaded (story toys only: the
## apartment's own versus toys are off in story mode, config house_toys = false).
func _spawn_cast_loaded() -> void:
	var h := house()
	var i := 0
	for t in _all_list("toys"):
		var room := str(t.get("room", str(t.get("marker", state.room + ".x")).get_slice(".", 0)))
		var key := str(t.get("id", "toy_%d" % i))
		i += 1
		if _named.has(key) or not bool(h.call("is_loaded", room)) or not StoryRooms.toy_present(t, room):
			continue
		var mk := str(t.get("marker", room + ".spawn"))
		var off := MapBuilder.v3(t.get("offset"), Vector3.ZERO)
		var moved := str(state.flags.get(_moved_key(key), ""))
		if moved != "" and moved.get_slice(".", 0) == room:
			mk = moved # the story moved it ("move_toy"): it stays there after a reload / the room streaming back
			off = Vector3.ZERO
		var xf := marker_xform(mk)
		var pos := xf.origin + room_xform(room).basis * off + Vector3.UP * 0.2
		var yaw := xf.basis.get_euler().y if not t.has("rot") else room_xform(room).basis.get_euler().y + deg_to_rad(float(t.rot))
		pos = ground_at(pos)
		var sp := {"type": str(t.type), "xform": Transform3D(Basis(Vector3.UP, yaw), pos), "toy": null, "timer": 0.0, "room": room}
		m.toy_spawners.append(sp)
		m._spawn_toy(sp)
		_named[key] = sp


## Save flag of a named toy the story moved (per chapter: the same friend starts elsewhere in the next one).
func _moved_key(toy_id: String) -> String:
	return "toy_at:%d:%s" % [state.chapter, toy_id]


## A spawn point resting on what is under it (a marker or offset may sit a little inside a table or in
## the air): a ray down from above finds the surface. Toys spawned inside furniture used to die at once.
func ground_at(pos: Vector3) -> Vector3:
	var space := m.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.5, pos + Vector3.DOWN * 8.0, Layers.WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return pos
	return (hit.position as Vector3) + Vector3.UP * 0.25


func _side_extras_changed() -> void:
	_spawn_cast_loaded()
	_setup_stub_spots()


func _on_room_loaded(room_id: String) -> void:
	_spawn_cast_loaded.call_deferred() # a physics frame later: the room's colliders are in the space
	_place_collectibles.call_deferred()
	_refresh_placeholders.call_deferred()
	if room_id == "bedroom":
		_build_camp()


## A room leaves memory: its pickups go too (they come back when it loads again).
func _on_room_unloaded(room_id: String) -> void:
	# free play: the story's own toys leave with their room (it walks every room: without this every kind met
	# stayed alive, 182 MB on Low); they come back when the room loads again. Ridden or carried ones stay.
	for key in (_named.keys() if postgame() else []): # chapters keep their cast across rooms (quests rely on it)
		var sp: Dictionary = _named[key]
		if str(sp.get("room", "")) != room_id or bool(sp.get("removed", false)):
			continue
		var toy: Variant = sp.get("toy")
		if toy != null and is_instance_valid(toy):
			if (toy as Pawn).occupant != null or str(house().call("room_of", (toy as Node3D).global_position)) != room_id:
				continue # ridden, or driven to a room that is still here
		m.toy_spawners.erase(sp)
		if toy != null and is_instance_valid(toy):
			(toy as Node).queue_free()
		_named.erase(key)
	if Settings.quality == 0:
		# Low: what the room's toys and pickups held (part meshes, sounds) goes with them
		WorldBatch.trim_mesh_cache.call_deferred()
		Sfx._streams.clear()
	for pk in _pickups.duplicate():
		if is_instance_valid(pk) and str(pk.get_meta("room", "")) == room_id:
			_pickups.erase(pk)
			_pickup_ids.erase(pk.cid)
			pk.queue_free()


func named_toy(id: String) -> Pawn:
	if not _named.has(id):
		return null
	var t: Variant = (_named[id] as Dictionary).toy
	return t if is_instance_valid(t) else null


func toy_name(toy: Pawn) -> String:
	for id in _named:
		if named_toy(id) == toy:
			for t in chap.get("toys", []):
				if str(t.get("id", "")) == id:
					return str(t.get("name", toy.display_name))
	return toy.display_name


## Why a named toy won't wake yet: its "asleep" text in the chapter's (or a side quest's) "toys" list, or "".
func asleep_text(toy: Pawn) -> String:
	for t in _all_list("toys"):
		if named_toy(str(t.get("id", ""))) == toy:
			return str(t.get("asleep", ""))
	return ""


func can_possess(toy: Pawn) -> bool:
	if toy == null:
		return false
	if toy.has_meta("story_enemy"):
		return false
	return toy.kind in state.toys_unlocked


func _tick_enemies() -> void:
	for tag in _enemies:
		for e in _enemies[tag]:
			if is_instance_valid(e) and (e as Pawn).has_meta("story_shield"):
				(e as Pawn).invulnerable_time = 1.0
		var list: Array = _enemies[tag]
		for e in list.duplicate():
			if not is_instance_valid(e) or not (e as Pawn).alive or not (e as Pawn).has_meta("story_enemy"):
				list.erase(e)
	if boss and (not is_instance_valid(boss) or not boss.alive or not boss.has_meta("story_enemy")):
		boss = null
		boss_changed.emit(null, "")


func enemy_spawned(tag: String, pawn: Pawn, boss_name := "") -> void:
	if not _enemies.has(tag):
		_enemies[tag] = []
	(_enemies[tag] as Array).append(pawn)
	if boss_name != "":
		boss = pawn
		boss_changed.emit(pawn, boss_name)


func enemies_left(tag: String) -> int:
	return (_enemies.get(tag, []) as Array).size()


# --- actions --------------------------------------------------------------------------------

func _enqueue(actions: Array) -> void:
	_queue.append_array(actions)


func run(actions: Array) -> void:
	_enqueue(actions)
	if _busy <= 0:
		_drain_queue()


func _drain_queue() -> void:
	while not _queue.is_empty() and _busy <= 0:
		var a: Dictionary = _queue.pop_front()
		_run_action(a)


func busy_begin() -> void:
	_busy += 1


func busy_end() -> void:
	_busy = maxi(_busy - 1, 0)


func _run_action(a: Dictionary) -> void:
	match str(a.get("do", "")):
		"dialogue":
			var id := str(a.get("id", ""))
			var def := StoryData.dialogue(id)
			if def.is_empty():
				return
			if bool(a.get("once", false)) and _seen_dialogue.has(id):
				return
			_seen_dialogue[id] = true
			var blocking := bool(a.get("scene", str(def.get("mode", "scene")) == "scene"))
			if dialogue:
				dialogue.set_meta("dialogue_id", id) # tests and tools: which dialogue is on screen
				dialogue.play(def, blocking)
				if blocking:
					busy_begin()
					dialogue.finished.connect(busy_end, CONNECT_ONE_SHOT)
		"note":
			if dialogue:
				dialogue.play({"mode": "radio", "lines": [{"who": str(a.get("who", "jules")), "en": str(a.get("text", ""))}]}, false)
		"cutscene":
			if cutscene:
				busy_begin()
				cutscene.finished.connect(busy_end, CONNECT_ONE_SHOT)
				cutscene.play(chap.get("cutscenes", {}).get(str(a.get("id", "")), []))
		"title":
			state.chapter_title_seen = state.chapter
			chapter_title.emit(str(chap.get("title", "")), str(chap.get("subtitle", "")))
			Game.music.sting("possess", false)
			busy_begin()
			get_tree().create_timer(3.2).timeout.connect(busy_end)
		"start_quest":
			# requires: quests that must all be done first (parallel quests joining into one)
			for r in a.get("requires", []):
				if str(state.quests.get(str(r), {}).get("status", "")) != "done":
					return
			_start_quest(str(a.get("id", "")))
		"unlock_toy":
			var k := str(a.get("kind", ""))
			if not (k in state.toys_unlocked):
				state.toys_unlocked.append(k)
				var nm := str(a.get("name", k.capitalize()))
				toast_msg(tr("New friend: %s") % tr(nm), "unlock")
				Game.music.sting("possess", false)
		"give_item":
			_got_item(str(a.get("item", "")))
		"take_item":
			take_item(str(a.get("item", "")))
		"flag":
			state.flags[str(a.get("flag", ""))] = a.get("value", true)
		"lock":
			ia().call("set_locked", str(a.get("id", "")), true, str(a.get("reason", "It's stuck.")))
		"unlock":
			ia().call("set_locked", str(a.get("id", "")), false, "")
		"contents":
			# setup re-runs on every load: an item already taken from this container (its saved "<id>.item"
			# state) is not put back (the button eye, the sergeant's map, Seven's key...)
			var cid := str(a.get("id", ""))
			var it := str(a.get("item", ""))
			var got: Dictionary = ia().call("get_state", cid + ".item")
			if it == "" or not (bool(got.get("collected", false)) and str(got.get("item", "")) == it):
				ia().call("set_contents", cid, it)
		"set_state":
			ia().call("set_state", str(a.get("id", "")), a.get("patch", {}))
		"spawn_enemy":
			StoryEnemies.spawn(self, a)
		"clear_enemies":
			StoryEnemies.clear(self, str(a.get("tag", "")))
		"toast":
			toast_msg(str(a.get("text", "")), str(a.get("kind", "info")))
		"music":
			# story tracks (docs/STORY.md §10); until a track exists the room's sets just keep playing
			var mid := str(a.get("id", ""))
			if mid == "stop":
				Game.music.context = "custom"
				Game.music.stop(float(a.get("fade", 2.0)))
			elif mid == "" or mid == "rooms":
				if Game.music.context == "custom":
					Game.music.context = "match"
					var tr_id: Variant = Game.music.call("_set_track", Game.music.get("_set"), 0)
					if str(tr_id) != "":
						Game.music.play(str(tr_id), 2.0)
			elif not MusicDirector.meta(mid).is_empty():
				Game.music.context = "custom"
				Game.music.play(mid, float(a.get("fade", 1.5)))
		"sting":
			Game.music.sting(str(a.get("name", "lead")), false)
		"score":
			# challenge score (target practice...): the running challenge, or the quest named in "quest"
			for cq in active:
				if cq.def.has("medals") and (not a.has("quest") or str(cq.id) == str(a.quest)):
					cq.score = int(cq.get("score", 0)) + int(a.get("add", 1))
					break
		"retry":
			retry_challenge(str(a.get("id", "")))
		"sfx":
			Sfx.play_ui(str(a.get("name", "")), float(a.get("db", -4.0)), false)
		"climb":
			# a climbing toy scrambles up a curtain / cord / towel to a marker (story-driven climb)
			var cp := hero_pawn()
			if cp:
				var to := marker_pos(str(a.get("marker", "")))
				var mid := Vector3(cp.global_position.x, to.y, cp.global_position.z)
				busy_begin()
				set_humans(false)
				var tw := create_tween()
				tw.tween_property(cp, "global_position", mid, float(a.get("time", 1.4))).set_trans(Tween.TRANS_SINE)
				tw.tween_property(cp, "global_position", to + Vector3.UP * 0.3, 0.4)
				tw.tween_callback(func() -> void:
					if is_instance_valid(cp):
						cp.velocity = Vector3.ZERO
						cp.reset_physics_interpolation()
					set_humans(true)
					busy_end())
				Sfx.play_at(str(a.get("sfx", "monkey_dash")), cp.global_position, -4.0)
		"teleport":
			var p := hero()
			if p and p.pawn:
				teleport_to(p.pawn, str(a.get("marker", "")))
		"checkpoint":
			_checkpoint = str(a.get("marker", _checkpoint))
			save_now()
		"save":
			save_now()
		"mood":
			StoryMood.apply(m, str(a.get("mood", "")), float(a.get("time", 1.5)))
		"wait":
			busy_begin()
			get_tree().create_timer(float(a.get("time", 1.0))).timeout.connect(busy_end)
		"eject":
			var p2 := hero()
			if p2 and p2.pawn and p2.pawn.is_toy:
				m.eject(p2.pawn)
		"chapter_end":
			_chapter_end(a)
		"move_toy":
			state.flags[_moved_key(str(a.get("toy", "")))] = str(a.get("marker", ""))
			var t := named_toy(str(a.get("toy", "")))
			if t:
				var xf := marker_xform(str(a.get("marker", "")))
				t.teleport_to(Transform3D(xf.basis, xf.origin + Vector3.UP * 0.3))   # (a jump, not a sweep: Pawn.teleport_to)
				t.velocity = Vector3.ZERO
				t.reset_physics_interpolation()
				Fx.burst(t.global_position + Vector3.UP * 2.0, Color(1, 0.9, 0.6), 1.0)
		"remove_toy":
			var t2 := named_toy(str(a.get("toy", "")))
			if t2:
				if t2.occupant:
					m.eject(t2)
				Fx.burst(t2.global_position + Vector3.UP * 2.0, StoryEnemies.DIMMED, 2.0)
				_named[str(a.get("toy", ""))] = {"toy": null, "removed": true}
				for sp in m.toy_spawners:
					if sp.toy == t2:
						sp.toy = null
						sp.timer = 1.0e9
				t2.queue_free()
		"launch":
			# the toaster (story fallback while the interact stub has no physics behind it)
			var pw := hero_pawn()
			if pw and (ia().call("find", "kitchen.toaster") == null or bool(a.get("always", false))):
				pw.velocity = Vector3(0, float(a.get("vy", 34.0)), 0)
				pw.global_position.y += 0.3
		"requires":
			if ia().has_method("set_requires"):
				ia().call("set_requires", str(a.get("id", "")), a.get("kinds", []))
		"unshield":
			for e in _enemies.get(str(a.get("tag", "")), []):
				if is_instance_valid(e):
					(e as Pawn).invulnerable_time = 0.0
					(e as Pawn).remove_meta("story_shield")
			toast_msg(str(a.get("text", "")), "info")
		"hazard":
			hazard_stop(str(a.get("id", "hazard")))
			var hz: Variant = load("res://src/story/story_hazard.gd").call("spawn", self, a)
			if hz != null:
				_hazards[str(a.get("id", "hazard"))] = hz
		"hazard_stop":
			hazard_stop(str(a.get("id", "")))
		"props":
			_spawn_props(a)
		"time_of_day":
			# light changes mid-chapter (House.set_time_of_day: morning / afternoon / golden / night)
			var hh := house()
			if hh and hh.has_method("set_time_of_day"):
				hh.call("set_time_of_day", str(a.get("value", "afternoon")), str(a.get("room", "")))
		"fx_burst":
			var fpos := Vector3.ZERO
			if a.has("toy") and named_toy(str(a.toy)):
				fpos = named_toy(str(a.toy)).global_position
			elif a.has("marker"):
				fpos = marker_pos(str(a.marker))
			elif hero_pawn():
				fpos = hero_pawn().global_position
			Fx.burst(fpos + Vector3.UP * float(a.get("up", 2.0)), Color(str(a.get("color", "#8ab4ff"))), float(a.get("size", 2.0)))
		"props_clear":
			var pr: Variant = _props.get(str(a.get("id", "")))
			if pr != null and is_instance_valid(pr):
				(pr as Node).queue_free()
			_props.erase(str(a.get("id", "")))
		"lantern":
			load("res://src/story/story_lantern.gd").call("place", self, str(a.get("marker", "")), str(a.get("glow", "cold"))) # loaded on demand (2 chapters)
		"":
			pass
		_:
			push_warning("[story] unknown action " + str(a))


func toast_msg(text: String, kind := "info") -> void:
	if text != "":
		toast.emit(text, kind)


# --- saving / chapters ------------------------------------------------------------------------

func save_now() -> void:
	if m.is_online() and not Game.is_authority():
		return
	if StoryState.current() != state or not is_inside_tree():
		# a director on its way out (its match is being replaced) never writes the slot again
		print("[story] save from a stale director skipped (chapter %d, %s)" % [state.chapter, state.room])
		return
	state.marker = _checkpoint
	var ix := ia()
	if ix.has_method("export_state"):
		state.interact = ix.call("export_state")
	state.save()


## Before the match is replaced (next chapter, menu): stop streaming and let a room that is building on a
## worker thread finish. Freeing the house mid-build froze the game for good (House._exit_tree waits on the
## task; seen in story_side after a teleport queued a room right before the next launch).
func settle_house() -> void:
	var h := house()
	if h == null or not is_instance_valid(h):
		return
	h.set("auto_stream", false)
	var t := 0.0
	while t < 15.0 and (int(h.get("_task")) >= 0 or str(h.get("_building")) != ""):
		await get_tree().process_frame
		t += get_process_delta_time()
		if not is_instance_valid(h):
			return


## Before the story's match goes (THE END, back to the menu / post-game): free the cast and the enemies
## (their rig caches go with the last pawn of each kind), drop parsed story data, voices and sounds, and
## on Low the part meshes nothing holds any more, so the next scene builds on a lighter base.
func release_story() -> void:
	for k in _named.keys():
		var t := named_toy(str(k))
		if t and t.occupant == null:
			m.toy_spawners.erase(_named[k])
			t.queue_free()
	_named.clear()
	for tag in _enemies.keys():
		for e in _enemies[tag]:
			if is_instance_valid(e):
				(e as Node).queue_free()
	_enemies.clear()
	for pk in _pickups:
		if is_instance_valid(pk):
			(pk as Node).queue_free()
	_pickups.clear()
	await get_tree().process_frame
	await get_tree().process_frame
	StoryData.clear_cache()
	StoryVoice.clear_cache()
	Sfx._streams.clear()
	if Settings.quality == 0:
		WorldBatch.trim_mesh_cache()


## Set-piece props from data (the cushion fort's walls): plain shapes with collision, freed by props_clear.
## action props {id, items: [{look "cushion" | "box", marker, offset, size [x,y,z], rot, color}]}
var _props := {}


func _spawn_props(a: Dictionary) -> void:
	var pid := str(a.get("id", "props"))
	var old: Variant = _props.get(pid)
	if old != null and is_instance_valid(old):
		(old as Node).queue_free()
	var root := Node3D.new()
	root.name = "Props_" + pid
	m.world_root.add_child(root)
	_props[pid] = root
	for it: Dictionary in a.get("items", []):
		var mk := str(it.get("marker", ""))
		var room := mk.get_slice(".", 0)
		var pos := marker_pos(mk) + room_xform(room).basis * MapBuilder.v3(it.get("offset"), Vector3.ZERO)
		var size := MapBuilder.v3(it.get("size"), Vector3(14, 7, 4))
		var col := Color(str(it.get("color", "#c8506a")))
		var body := StaticBody3D.new()
		body.collision_layer = Layers.WORLD
		body.collision_mask = 0
		root.add_child(body)
		body.global_position = pos + Vector3.UP * size.y * 0.5
		body.rotation.y = room_xform(room).basis.get_euler().y + deg_to_rad(float(it.get("rot", 0.0)))
		var mat: Material = Mats.matte(col) if str(it.get("look", "cushion")) == "cushion" else Mats.toy(col, 0.5, "matte")
		MeshGen.rbox(size, minf(size.y, size.z) * 0.35, mat, Vector3.ZERO, body)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		body.add_child(cs)


func hazard_stop(hid: String) -> void:
	var hz: Variant = _hazards.get(hid)
	if hz != null and is_instance_valid(hz):
		(hz as Node).queue_free()
	_hazards.erase(hid)


func _chapter_end(a: Dictionary) -> void:
	ending = true # StoryHud hides the gameplay HUD for the rest of the chapter
	busy_begin()
	set_humans(false)
	var next := state.chapter + 1
	var last := next > StoryData.chapter_count()
	chapter_title.emit(str(a.get("title", "To be continued..." if last else "Chapter complete")), str(a.get("subtitle", chap.get("title", ""))))
	Game.music.sting("lead", false)
	await get_tree().create_timer(4.0).timeout
	await settle_house()
	if StoryState.current() != state:
		return
	if last:
		state.flags["story_done"] = true
		_checkpoint = str(StoryData.chapter_for(state).get("start", "hallway.mid")) # Continue: free play start
		save_now()
		await release_story()
		Game.go_to_menu()
		return
	state.chapter = next
	state.quests = state.quests.duplicate()
	var nc := StoryData.chapter(next)
	state.room = str(nc.get("room", state.room))
	state.marker = str(nc.get("start", state.room + ".start"))
	_checkpoint = state.marker
	state.save()
	StoryLaunch.start(state.slot, false, state.difficulty, state)
