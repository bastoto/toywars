extends RefCounted
## Story-mode test scenarios (story lane). Run: tools/shot.ps1 -Scenario story_ch1 (see docs/STORY.md).

var dev: Node
var m: Match
var d: StoryDirector
var p: Participant
var rc: RemoteController

const SLOT := 2     ## test slot (slots 0-1 stay the player's)


func _boot(slot := SLOT) -> void:
	StoryState.delete_slot(slot)
	StoryState.set_current(null)
	StoryLaunch.start(slot, true, 1)
	while Game.match_node == null or not Game.match_node.is_node_ready():
		await dev.get_tree().process_frame
	await dev.frames(8)
	m = Game.match_node
	m.config["stay_after_end"] = true
	d = StoryDirector.of_match()
	p = m.local_participants()[0]
	rc = dev.script_controller(p)


func _ia() -> Node:
	return StoryApi.interact()


func _obj() -> String:
	var t := d.tracked()
	if t.is_empty():
		return "(none)"
	return "%s #%d %s" % [t.quest.id, t.quest.i, str((t.obj as Dictionary).get("type", ""))]


## Plays out blocking dialogue (and cutscenes), screenshotting the first line of each.
func _talk(tag: String, max_t := 30.0) -> void:
	var t := 0.0
	var shot_done := false
	while t < max_t:
		await dev.wait(0.25)
		t += 0.25
		if d.cutscene and d.cutscene._i >= 0:
			if not shot_done:
				await dev.wait(1.2)
				await dev.shot(tag + "_cut")
				shot_done = true
			continue
		if d.dialogue.is_blocking():
			if not shot_done:
				await dev.wait(1.0)
				await dev.shot(tag)
				shot_done = true
			d.dialogue.dev_advance()
			continue
		var ty := _obj().get_slice(" ", 2)
		if d._busy <= 0 and t > 0.6 and not (ty in ["talk", "cutscene", "wait"]) and d._queue.is_empty():
			return


## The player's pawn is null between a knock-over and the respawn (and during a possession hand-over):
## wait for it. A release export has no null check on `p.pawn.x`: touching it there was the story_ch1
## access violation (debug templates only print a SCRIPT ERROR).
func _wait_pawn(limit := 12.0) -> bool:
	var t := 0.0
	while not _has_pawn() and t < limit:
		await dev.wait(0.1)
		t += 0.1
	if not _has_pawn():
		dev.log_line("NO PAWN after %.0f s" % limit)
	return _has_pawn()


func _has_pawn() -> bool:
	return p != null and is_instance_valid(p.pawn) and p.pawn.is_inside_tree()


## Marker (+ room-local offset): loads the marker's room first.
## The hero's pawn, waiting out a respawn (knocked over, wrecked): it is null for a moment, and the release
## VM crashes on a null access where the debug build only prints a SCRIPT ERROR.
func _pawn_ready(max_t := 12.0) -> bool:
	var t := 0.0
	while (p == null or p.pawn == null or not is_instance_valid(p.pawn)) and t < max_t:
		await dev.wait(0.2)
		t += 0.2
	return p != null and p.pawn != null and is_instance_valid(p.pawn)


func _tpm(marker: String, off := Vector3.ZERO, yaw := 0.0) -> void:
	if not await _wait_pawn():
		return
	d.teleport_to(p.pawn, marker)
	if off != Vector3.ZERO and _has_pawn():
		_tp(p.pawn.global_position + d.room_xform(marker.get_slice(".", 0)).basis * off, yaw)
	await dev.wait(0.2)


func _tp(pos: Vector3, yaw := 0.0) -> void:
	if not _has_pawn():
		dev.log_line("tp skipped: no pawn")
		return
	var pw := p.pawn
	if pw == null or not is_instance_valid(pw):
		return
	pw.global_position = pos + Vector3.UP * 0.3
	pw.velocity = Vector3.ZERO
	pw.reset_physics_interpolation()
	rc.set_aim(yaw, -0.1)


func _use(id: String) -> void:
	if id == "living_room.remote":
		id = "living_room.remote_ch_up" # the remote relays any button press as "living_room.remote"
	var ok := false
	await _pawn_ready()
	var n: Node = _ia().call("find", id)
	if n is StoryPlaceholder:
		dev.log_line("PLACEHOLDER USED %s (no real object with this id)" % id)
	elif n == null:
		dev.log_line("MISSING OBJECT %s" % id)
	if n and await _wait_pawn():
		ok = _ia().call("server_try", p.pawn, id, str(n.call("primary_verb")), true)
		# a revealed item is taken right away
		await dev.wait(0.6)
		if _ia().call("find", id + ".item") != null and _has_pawn():
			_ia().call("server_try", p.pawn, id + ".item", "collect", true)
	dev.log_line("use %s -> %s  (obj %s)" % [id, ok, _obj()])


func _possess() -> void:
	rc.state.possess = true
	await dev.wait(0.6)
	await _wait_pawn()
	dev.log_line("pawn now %s" % (p.pawn.kind if _has_pawn() else "none"))


func ch1(the_dev: Node) -> void:
	dev = the_dev
	await _boot()
	dev.log_line("story chapter %d, obj %s" % [d.state.chapter, _obj()])
	await _talk("c1_01_wake", 40.0)
	await dev.wait(0.5)
	dev.log_line("after wake: %s" % _obj())
	await dev.shot("c1_02_desk")
	# the walkie-talkie
	var w := d.marker_pos("bedroom.desk_walkie")
	_tp(w + Vector3(3, 0, 0), PI * 0.5)
	await dev.wait(0.5)
	await dev.shot("c1_03_walkie_prompt")
	await _use("bedroom.walkie_talkie")
	await _talk("c1_04_radio")
	dev.log_line("after radio: %s" % _obj())
	await dev.wait(1.0)
	await dev.shot("c1_05_objective_down")
	await _tpm("bedroom.floor_desk")
	await dev.wait(0.8)
	dev.log_line("after floor: %s" % _obj())
	# the empty night-light socket by the bed (S4 beat)
	var nl: Variant = _ia().call("find", "bedroom.night_light")
	if nl != null:
		var np := (nl as Node3D).global_position
		var inward := d.local_to_world("bedroom", Vector3.ZERO) - np
		inward.y = 0.0
		_tp(Vector3(np.x, d.local_to_world("bedroom", Vector3.ZERO).y, np.z) + inward.normalized() * 4.0, 0.0)
		await dev.wait(0.4)
	await _use("bedroom.night_light")
	await _talk("c1_05b_nightlight")
	dev.log_line("after night-light: %s" % _obj())
	await _tpm("bedroom.bed", Vector3(6, 0, 0))
	await dev.wait(0.5)
	await _talk("c1_06_bramble")
	dev.log_line("after bramble: %s" % _obj())
	# books
	_tp(d.local_to_world("bedroom", Vector3(54, 0, 14)), -PI * 0.5)
	await dev.wait(0.6)
	await dev.shot("c1_07_books")
	await _use("bedroom.book_4") # an empty one first (book_2 holds the sergeant's map)
	await dev.wait(0.5)
	for k in 3: # pull the book out, open it... until the button eye is in the bag
		if d.has_item("button_eye"):
			break
		await _use("bedroom.book_3")
		await dev.wait(1.0)
	await dev.shot("c1_08_eye_found")
	dev.log_line("inventory %s obj %s" % [d.state.inventory, _obj()])
	# deliver
	var br := d.named_toy("bramble")
	dev.log_line("bramble %s" % (br.global_position if br else "MISSING"))
	_tp(br.global_position + Vector3(4, 0, 0), PI * 0.5)
	await dev.wait(0.6)
	await _talk("c1_09_spark")
	dev.log_line("unlocked %s obj %s" % [d.state.toys_unlocked, _obj()])
	_tp(br.global_position + Vector3(2.5, 0, 0), PI * 0.5)
	await dev.wait(0.3)
	await _possess()
	await dev.wait(1.0)
	await dev.shot("c1_10_bramble_possessed")
	dev.log_line("after possess: %s" % _obj())
	# toy chest as Bramble
	await _tpm("bedroom.camp", Vector3(0, 0, -4))
	await dev.wait(0.8)
	await dev.shot("c1_11_chest")
	await _use("bedroom.toy_chest")
	await _talk("c1_12_camp")
	dev.log_line("after chest: %s" % _obj())
	# bring some lost soldiers home (still riding Bramble): base camp fills up
	for c in StoryData.collectibles().get("soldier", []):
		if str(c.get("room", "")) == "bedroom" and c.has("pos") and float(c.pos[1]) < 30.0:
			_tp(d.local_to_world("bedroom", MapBuilder.v3(c.pos)), 0.0)
			await dev.wait(0.4)
	dev.log_line("soldiers %s" % [d.state.collectibles.get("soldier", [])])
	var camp := d.marker_pos("bedroom.camp")
	dev.camera_at(0, camp + Vector3(12, 4, -8), camp + Vector3(-3, 1, -2))
	await dev.wait(0.6)
	await dev.shot("c1_12b_camp_soldiers")
	dev.camera_release(0)
	while d.dialogue.is_playing():
		d.dialogue.dev_advance()
		await dev.wait(0.1)
	await _possess()
	await dev.wait(1.0)
	await _talk("c1_13_cold", 40.0)
	dev.log_line("after cold: %s  clash left %d" % [_obj(), d.enemies_left("clash")])
	await dev.wait(1.0)
	await dev.shot("c1_14_clash_fight")
	var clash: Pawn = d._enemies.get("clash", [null])[0]
	if clash:
		dev.log_line("clash hp %.0f / %.0f" % [clash.health, clash.max_health])
		dev.camera_at(0, clash.global_position + Vector3(7, 5, 7), clash.global_position + Vector3.UP * 2.0)
		await dev.wait(0.8)
		await dev.shot("c1_15_clash_close")
		dev.camera_release(0)
		clash.take_damage(clash.health + 10.0, p.id)
		await dev.wait(0.8)
		dev.log_line("clash after: alive %s calmed %s" % [clash.alive, clash.has_meta("story_calmed")])
	await dev.wait(1.5)
	await _talk("c1_16_clash_down")
	dev.log_line("after clash: %s unlocked %s" % [_obj(), d.state.toys_unlocked])
	# S6: the sergeant's map and the alarm clock, solved step by step (screenshots of each step)
	var guard := 0
	while guard < 40:
		guard += 1
		var cur: Dictionary = {}
		for aq in d.active:
			if str(aq.id) in ["c1_sarge", "c1_clock"]:
				cur = aq
		if cur.is_empty():
			break
		while d.dialogue.is_blocking():
			d.dialogue.dev_advance()
			await dev.wait(0.1)
		var co := d.current_objective(cur)
		await _solve(cur, co)
		await dev.wait(0.8)
		await dev.shot("c1_16b_%s_%d" % [cur.id, int(cur.i)])
	await _be("trooper")
	dev.log_line("after sergeant: %s soldiers %s" % [_obj(), d.state.collectibles.get("soldier", [])])
	# Dash and the race
	var dash := d.named_toy("dash")
	_tp(dash.global_position + Vector3(3, 0, 0), PI * 0.5)
	await dev.wait(0.4)
	await _possess()
	await dev.wait(1.0)
	await dev.shot("c1_17_dash")
	dev.log_line("after dash: %s race %s" % [_obj(), d.race_info()])
	for cp in ["bedroom.race_1", "bedroom.race_2", "bedroom.race_3", "bedroom.race_4", "bedroom.race_5"]:
		await _tpm(cp)
		await dev.wait(0.5)
		if cp == "bedroom.race_2":
			await dev.shot("c1_18_race")
	await _tpm("bedroom.door", Vector3(0, 0, -2))
	await dev.wait(0.5)
	await _talk("c1_19_door")
	dev.log_line("after race: %s" % _obj())
	if dev.args.has("knockdown"):   # (the release crash: the player knocked over right before a pawn access)
		dev.log_line("knockdown: player knocked over before possessing")
		p.pawn.take_damage(99999.0, -1)
	await _possess()
	await dev.wait(0.6)
	await _tpm("bedroom.door", Vector3(0, 0, -3))
	await dev.wait(0.5)
	await _use("hallway.door_bedroom")
	await dev.wait(1.5)
	await dev.shot("c1_20_end")
	dev.log_line("save: %s" % JSON.stringify(StoryState.load_slot(SLOT).to_dict()).left(600))


## Menus: Story menu slots, the pause journal (quests / map / finds), French.
func ui(the_dev: Node) -> void:
	dev = the_dev
	await _boot()
	await _talk("ui_01", 40.0)
	m.toggle_pause(p)
	await dev.wait(0.5)
	await dev.shot("ui_02_pause")
	var pm: Node = m.get("_pause_menu")
	pm.call("_open_sub", StoryJournal.new())
	await dev.wait(0.5)
	await dev.shot("ui_03_journal_quests")
	var j: StoryJournal = pm.get("_sub")
	j._set_tab(1)
	await dev.wait(0.3)
	await dev.shot("ui_03b_journal_challenges")
	j._set_tab(2)
	await dev.wait(0.3)
	await dev.shot("ui_04_journal_map")
	j._set_tab(3)
	await dev.wait(0.3)
	await dev.shot("ui_05_journal_finds")
	# the Story menu (slots) from the main menu
	Game.go_to_menu()
	await dev.wait(2.5)
	var mm := dev.get_tree().current_scene
	if mm and mm.has_method("push"):
		mm.call("push", StoryMenu.new())
		await dev.wait(0.8)
		await dev.shot("ui_06_story_menu")


# --- smoke: plays the whole main path by solving each objective (data check) -------------------

func _attach() -> void:
	# a new match: never the one we were just in (its scene may still be up for a frame or two)
	while Game.match_node == null or Game.match_node == m or not Game.match_node.is_node_ready() or StoryDirector.of_match() == null:
		await dev.get_tree().process_frame
	await dev.frames(10)
	m = Game.match_node
	m.config["stay_after_end"] = true
	d = StoryDirector.of_match()
	p = m.local_participants()[0]
	rc = dev.script_controller(p)
	for pp in m.participants:
		if pp.trooper:
			pp.trooper.invulnerable_time = 1.0e9


func _toy_of_kind(kind: String, named := "") -> Pawn:
	if named != "":
		var t := d.named_toy(named)
		if t:
			return t
	for n in m.get_tree().get_nodes_in_group("toys"):
		var t2 := n as Pawn
		if t2.kind == kind and t2.alive and not t2.has_meta("story_enemy") and t2.occupant == null:
			return t2
	return null


func _be(kind: String, named := "") -> void:
	await _wait_pawn()
	if _has_pawn() and p.pawn.kind == kind and (named == "" or p.pawn == d.named_toy(named)):
		return
	if _has_pawn() and p.pawn.is_toy:
		rc.state.possess = true
		await dev.wait(0.5)
	if kind == "trooper" or kind == "":
		return
	var t := _toy_of_kind(kind, named)
	if t == null:
		var seen: Array = []
		for n in m.get_tree().get_nodes_in_group("toys"):
			var tp := n as Pawn
			seen.append("%s%s%s%s" % [tp.kind, "" if tp.alive else " dead", " occ" if tp.occupant else "", " enemy" if tp.has_meta("story_enemy") else ""])
		dev.log_line("SMOKE: no toy of kind %s (%s); hero %s; toys %s" % [kind, named, p.pawn.kind if p.pawn else "none", seen])
		return
	# beside it, then (a toy up on furniture: the side may be thin air) right next to it from other sides
	for off: Vector3 in [t.global_basis.x * (t.possess_radius * 0.6), -t.global_basis.x * (t.possess_radius * 0.6),
			t.global_basis.z * (t.possess_radius * 0.6), Vector3.UP * 1.5]:
		if not is_instance_valid(t):
			return
		_tp(t.global_position + off, 0.0)
		await dev.wait(0.3)
		rc.state.possess = true
		await dev.wait(0.6)
		if p.pawn and p.pawn.kind == kind:
			return


func _container_of(item: String) -> String:
	for a in d.chap.get("setup", []):
		if str(a.get("do", "")) == "contents" and str(a.get("item", "")) == item:
			return str(a.id)
	return ""


func _solve(q: Dictionary, o: Dictionary) -> void:
	var ty := str(o.get("type", ""))
	match ty:
		"goto", "stealth":
			if o.has("kind"):
				await _be(str(o.kind))
			if o.has("toy") and d.named_toy(str(o.toy)):
				_tp(d.named_toy(str(o.toy)).global_position + Vector3(3, 0, 0), 0.0)
			elif o.has("marker"):
				await _tpm(str(o.marker))
		"evade":
			if o.has("kind"):
				await _be(str(o.kind))
			# wait for the hazard to be elsewhere, then step onto the goal
			var hz: Variant = d._hazards.get(str(o.get("hazard", "")))
			var goal := d.marker_pos(str(o.get("marker", "")))
			for k in 40:
				if hz == null or not is_instance_valid(hz) or not (hz as Node).call("catches", goal):
					break
				await dev.wait(0.25)
			await _tpm(str(o.marker))
		"collected":
			var have: Array = d.state.collectibles.get(str(o.get("cat", "soldier")), [])
			var k := 0
			while have.size() < int(o.get("count", 1)):
				have.append("smoke_%d" % k)
				k += 1
			d.state.collectibles[str(o.get("cat", "soldier"))] = have
		"interact":
			if _ia().call("find", str(o.target)) == null and o.has("marker"):
				# its room isn't loaded (the hero is elsewhere): walk over first, as a player would
				await _tpm(str(o.marker))
				for k in 20:
					if _ia().call("find", str(o.target)) != null:
						break
					await dev.wait(0.25)
			await _be(str(o.get("kind", "trooper")) if o.has("kind") else ("" if _has_pawn() and p.pawn.is_toy and not str(o.target).contains("door") else "trooper"))
			await _use(str(o.target))
		"collect", "have":
			var c := _container_of(str(o.item))
			if c != "":
				await _be("trooper")
				# the container's room may not be streamed in yet: walk (teleport) to the objective's marker first
				if _ia().call("find", c) == null and str(o.get("marker", "")) != "":
					await _tpm(str(o.get("marker", "")))
					await dev.wait(1.5)
				_ia().call("set_locked", c, false, "")
				for k in 3: # pull, open... until the item shows
					if d.has_item(str(o.item)) or _ia().call("find", c + ".item") != null:
						break
					await _use(c)
					await dev.wait(1.2)
				if _ia().call("find", c + ".item") != null and await _wait_pawn():
					_ia().call("server_try", p.pawn, c + ".item", "collect", true)
			else:
				d.state.inventory[str(o.item)] = 1
		"deliver":
			if not d.has_item(str(o.item)):
				d.state.inventory[str(o.item)] = 1
			var tg := d.named_toy(str(o.get("toy", "")))
			if tg:
				_tp(tg.global_position + Vector3(2, 0, 0), 0.0)
			else:
				await _tpm(str(o.get("marker", "")))
		"possess":
			await _be(str(o.get("kind", "")), str(o.get("toy", "")))
		"unpossess":
			await _be("trooper")
		"defeat":
			for e in d._enemies.get(str(o.tag), []).duplicate():
				if is_instance_valid(e):
					(e as Pawn).remove_meta("story_shield")
					(e as Pawn).invulnerable_time = 0.0
					(e as Pawn).take_damage((e as Pawn).health + 5.0, p.id)
		"race", "timed":
			await _be(str(o.get("kind", "racer")))
			if p.pawn and is_instance_valid(p.pawn):
				# teleporting through hoops while rooms stream (multi-second frames on a loaded machine) can
				# smash a plane into a wall: the test checks the route logic, not the flying
				p.pawn.invulnerable_time = maxf(p.pawn.invulnerable_time, 30.0)
			await _race_through(o)
		"survive":
			q.t = maxf(float(q.t), float(o.get("time", 30.0)) + 0.1)
		"sequence":
			for t in o.get("targets", []):
				await _use(str(t))
				await dev.wait(0.1)
		"state":
			_ia().call("set_state", str(o.target), {str(o.get("key", "open")): o.get("value", true)})
		"talk", "cutscene", "wait", "chapter_end":
			pass


## Race objectives (interact lane, milestone L): check each leg is geometrically open (a ray between
## consecutive checkpoints, world + props), then move the toy through the hoops in order, holding it in each
## until the director counts it (a slow streaming frame can carry a plane past a hoop between two ticks).
## The test checks the route and the story logic, not the flying; it logs what it did.
func _race_through(o: Dictionary) -> void:
	var cps: Array = o.get("checkpoints", [])
	var blocked := []
	for i in range(1, cps.size()):
		var a := d.marker_pos(str(cps[i - 1]))
		var b := d.marker_pos(str(cps[i]))
		var rq := PhysicsRayQueryParameters3D.create(a + Vector3.UP * 2.0, b + Vector3.UP * 2.0)
		rq.collision_mask = Layers.WORLD | Layers.PROPS
		if not m.get_world_3d().direct_space_state.intersect_ray(rq).is_empty():
			blocked.append("%s>%s" % [cps[i - 1], cps[i]])
	var w0 := Time.get_ticks_msec()
	while d._race.is_empty() and Time.get_ticks_msec() - w0 < 3000:
		await dev.wait(0.1) # the race starts on the director's next tick
	var passed := 0
	for i in cps.size():
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 4000:
			if d._race.is_empty() or int(d._race.get("cp", 0)) > i:
				break
			if _has_pawn():
				_tp(d.marker_pos(str(cps[i])), 0.0)
			await dev.wait(0.1)
		if d._race.is_empty() or int(d._race.get("cp", 0)) > i:
			passed += 1
	dev.log_line("SMOKE race moved through %d / %d checkpoints%s" % [passed, cps.size(),
		(", legs with geometry in the straight line (fine for a curved flight): " + ", ".join(blocked)) if not blocked.is_empty() else ", every leg open"])


func smoke(the_dev: Node) -> void:
	dev = the_dev
	var slot := SLOT
	StoryState.delete_slot(slot)
	StoryState.set_current(null)
	var first := int(dev.args.get("from", "1"))
	if first > 1:
		var st := StoryState.new()
		st.slot = slot
		st.chapter = first
		var c := StoryData.chapter(first)
		st.room = str(c.room)
		st.marker = str(c.start)
		st.toys_unlocked = ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"]
		st.save()
		StoryLaunch.start(slot, false)
	else:
		StoryLaunch.start(slot, true, 1)
	var chapters := StoryData.chapter_count()
	var last_key := ""
	var stuck := 0.0
	var shots := {}
	while true:
		await _attach()
		var ch := d.state.chapter
		dev.log_line("SMOKE chapter %d '%s' room %s" % [ch, d.chap.get("title", ""), d.state.room])
		var cast_info: Array = []
		for k in d._named:
			var tt := d.named_toy(k)
			cast_info.append("%s=%s" % [k, (str(tt.kind) + "@" + str(tt.global_position.snapped(Vector3.ONE))) if tt else "null " + str(d._named[k].keys())])
		dev.log_line("SMOKE cast %s" % [cast_info])
		var alive: Array = []
		for pid in d._placeholders:
			if d._placeholders[pid].node != null and is_instance_valid(d._placeholders[pid].node):
				alive.append(pid)
		dev.log_line("SMOKE placeholders still standing in for unbuilt objects: %s" % [alive])
		while is_instance_valid(m) and Game.match_node == m:
			await dev.wait(0.3)
			if not is_instance_valid(d) or not is_instance_valid(m) or Game.match_node != m:
				break
			var beats := str(dev.args.get("beatids", "")).split("+", false)
			if d.dialogue and d.dialogue.is_playing() and d.dialogue.is_blocking():
				if not shots.has(ch):
					shots[ch] = true
					await dev.shot("smoke_ch%d_dialogue" % ch)
				var did := str(d.dialogue.get_meta("dialogue_id", ""))
				if did in beats:
					# a story beat to look at: one frame per line, once the line is fully shown
					var li := int(d.dialogue.get("_i"))
					if not shots.has(did + str(li)):
						shots[did + str(li)] = true
						await dev.wait(2.2)
						await dev.shot("smoke_line_%s_%d" % [did, li])
				d.dialogue.dev_advance()
				continue
			if d.cutscene and d.cutscene._i >= 0:
				if dev.args.has("talkshots") and not shots.has("cut%d_%s" % [ch, str(d.tracked().get("quest", {}).get("id", ""))]):
					# inside the camera rail: a frame early, a frame late
					shots["cut%d_%s" % [ch, str(d.tracked().get("quest", {}).get("id", ""))]] = true
					await dev.wait(1.2)
					await dev.shot("smoke_cut_%d_a" % ch)
					await dev.wait(2.6)
					await dev.shot("smoke_cut_%d_b" % ch)
				if dev.args.has("talkshots"):
					await dev.wait(0.3) # let the rail play out (held shots carry their dialogue)
				else:
					d.cutscene._end()
				continue
			if d._busy > 0:
				continue
			var t := d.tracked()
			if t.is_empty():
				continue
			if not bool(t.quest.def.get("main", false)):
				continue # the smoke plays the main path only
			var o: Dictionary = t.obj
			var key := "%d:%s:%d" % [ch, t.quest.id, t.quest.i]
			if key != last_key:
				last_key = key
				stuck = 0.0
				dev.log_line("  %s %s  %s" % [key, str(o.get("type", "")), str(o.get("text", ""))])
				if dev.args.has("talkshots") and (str(o.get("type", "")) in ["talk", "cutscene", "wait", "evade", "sequence"] or str(t.quest.id) == "c4_tune") and not shots.has(key):
					shots[key] = true # story beats (S16 visual pass): what the player sees during the scene
					await dev.wait(1.6)
					await dev.shot("smoke_beat_%s" % key.replace(":", "_"))
				if str(o.get("type", "")) in ["defeat", "survive", "possess"] and not shots.has(key):
					shots[key] = true
					await dev.wait(0.6)
					await dev.shot("smoke_%s" % key.replace(":", "_"))
			stuck += 0.3
			if stuck > 25.0:
				dev.log_line("SMOKE STUCK at %s (%s)" % [key, JSON.stringify(o).left(200)])
				dev.exit_code = 6
				return
			await _solve(t.quest, o)
			if str(o.get("type", "")) == "interact" and _ia().call("find", str(o.get("target", ""))) != null and not shots.has(key + "i"):
				shots[key + "i"] = true
				await dev.wait(1.2)
				await dev.shot("smoke_real_%s" % key.replace(":", "_"))
		await dev.wait(1.0)
		if StoryState.current() == null:
			break
		if StoryState.current().flag("story_done"):
			break
		continue
		if d.state.chapter >= chapters and d.state.flag("story_done"):
			break
		if Game.match_node == null:
			await dev.wait(1.0)
			if StoryState.current() and StoryState.current().flag("story_done"):
				break
	dev.log_line("SMOKE DONE: all %d chapters" % chapters)


# --- finds: every collectible and marker stands on something and is not inside a wall ---------

func _probe(pos: Vector3) -> String:
	var space := m.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.2, pos + Vector3.DOWN * 2.5, Layers.SOLID)
	var hit := space.intersect_ray(q)
	var out := ""
	if hit.is_empty():
		out += "floating "
	elif (hit.position as Vector3).y < pos.y - 1.2:
		out += "floating(%.1f) " % (pos.y - (hit.position as Vector3).y)
	var sq := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.5
	sq.shape = sph
	sq.transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * 0.9)
	sq.collision_mask = Layers.WORLD
	if not space.intersect_shape(sq, 1).is_empty():
		out += "buried "
	return out


func finds(the_dev: Node) -> void:
	dev = the_dev
	var rooms := {"bedroom": 1, "kitchen": 2, "bathroom": 3, "living_room": 4, "hallway": 2}
	var bad := 0
	for room in rooms:
		var st := StoryState.new()
		st.slot = SLOT
		st.chapter = rooms[room]
		st.room = room
		st.marker = room + ".spawn"
		st.save()
		StoryState.set_current(null)
		StoryLaunch.start(SLOT, false)
		await dev.wait(0.5)
		await _attach()
		await dev.wait(1.0)
		var n := 0
		var all := StoryData.collectibles()
		for cat in all:
			if not (all[cat] is Array):
				continue
			for c in all[cat]:
				if str(c.get("room", "")) != room or not c.has("pos"):
					continue
				n += 1
				var r := _probe(d.local_to_world(room, MapBuilder.v3(c.pos)))
				if r != "":
					bad += 1
					dev.log_line("FIND %s %s %s: %s" % [room, cat, c.id, r])
		for mk in StoryMarkers.M:
			if not str(mk).begins_with(room + ".") or str(mk).contains("cam") or str(mk).contains("ring_"):
				continue
			n += 1
			var r2 := _probe(d.marker_pos(mk))
			if r2 != "":
				bad += 1
				dev.log_line("MARKER %s: %s" % [mk, r2])
		dev.log_line("finds %s: %d checked" % [room, n])
	dev.log_line("FINDS RESULT: %d problems" % bad)


# --- race: drives Dash through chapter 1's hoops with a simple steering script (is it doable?) ---

func race(the_dev: Node) -> void:
	dev = the_dev
	await _boot()
	await _talk("r0", 40.0)
	d.state.toys_unlocked = ["teddy", "racer"]
	var o := {}
	for q in StoryData.chapter(1).quests:
		if q.id == "c1_door":
			o = q.objectives[1]
	d._start_quest("c1_door")
	await dev.wait(0.5)
	var dash := d.named_toy("dash")
	await _be("racer", "dash")
	if not await _wait_pawn():
		return
	dev.log_line("in %s" % p.pawn.kind)
	var cps: Array = o.checkpoints
	var t0 := Time.get_ticks_msec()
	var i := 0
	if p.pawn == null:
		dev.log_line("RACE: no pawn")
		return
	var last := p.pawn.global_position
	var still := 0.0
	var k := 0
	while i < cps.size() and Time.get_ticks_msec() - t0 < 60000:
		var tgt := d.marker_pos(str(cps[i]))
		if not _has_pawn():
			await _wait_pawn()
			continue
		var pw := p.pawn
		if pw == null or not is_instance_valid(pw):
			await dev.wait(0.2)
			continue
		var to := tgt - pw.global_position
		var fwd := -pw.global_basis.z
		var ang := Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z))
		rc.set_aim(atan2(-to.x, -to.z), -0.1)
		rc.state.move = Vector2(clampf(ang * 2.0, -1.0, 1.0), 1.0 if absf(ang) < 1.6 else 0.6)
		rc.state.sprint = true
		await dev.wait(0.1)
		if Vector2(to.x, to.z).length() < 8.0:
			dev.log_line("hoop %d at %.1f s" % [i, (Time.get_ticks_msec() - t0) / 1000.0])
			i += 1
		still = still + 0.1 if pw.global_position.distance_to(last) < 0.3 else 0.0
		last = pw.global_position
		if still > 1.5:
			dev.log_line("STUCK near %s heading for %s" % [pw.global_position.snapped(Vector3.ONE), cps[i]])
			rc.state.move = Vector2(1, -1)
			await dev.wait(0.9)
			still = 0.0
		k += 1
		if k % 40 == 0:
			await dev.shot("race_%d" % (k / 40))
	rc.state.move = Vector2.ZERO
	dev.log_line("RACE %s in %.1f s (limit %s), race info %s" % ["DONE" if i >= cps.size() else "FAILED", (Time.get_ticks_msec() - t0) / 1000.0, o.time, d.race_info()])


# --- side: every side quest, started in its chapter and solved objective by objective -----------

func side(the_dev: Node) -> void:
	dev = the_dev
	var done := 0
	var all := StoryData.side_quests()
	var only := str(dev.args.get("only", ""))
	if only == "":
		# challenges (medal courses) are checked by the interact lane's ixchk; the solver skips them
		all = all.filter(func(q: Dictionary) -> bool: return not bool(q.get("challenge", false)))
	for sq in all:
		if only != "" and not (str(sq.id) in only.split("+")):
			continue
		var st := StoryState.new()
		st.slot = SLOT
		st.chapter = int(sq.get("chapter", 1))
		var c := StoryData.chapter(st.chapter)
		st.room = str(sq.get("room", c.room))
		st.marker = st.room + ".start"
		st.toys_unlocked = ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"]
		# the chapter's main quests count as done (no scenes in the way), except the side quest's
		for q in c.get("quests", []):
			st.quests[str(q.id)] = {"status": "done", "obj": 99}
		if bool(sq.get("postgame", false)) or str(dev.args.get("free", "")) == "1": # interact lane: free play (after THE END)
			st.flags["story_done"] = true
			for n in range(1, StoryData.chapter_count() + 1): # the whole story is behind you
				for q2 in StoryData.chapter(n).get("quests", []):
					st.quests[str(q2.id)] = {"status": "done", "obj": 99}
			st.room = str(StoryData.chapter_for(st).get("start", "hallway.mid")).get_slice(".", 0)
			st.marker = str(StoryData.chapter_for(st).get("start", "hallway.mid"))
		st.save()
		StoryState.set_current(null)
		if d != null and is_instance_valid(d):
			await d.settle_house() # as a chapter change does: no room building while the match is replaced
		StoryLaunch.start(SLOT, false, 1, st)
		await dev.wait(0.5)
		await _attach()
		await dev.wait(0.5)
		if not d.state.quests.has(str(sq.id)):
			d._start_quest(str(sq.id))
		var cast_info: Array = []
		for k in d._named:
			var tt := d.named_toy(k)
			cast_info.append("%s=%s" % [k, (str(tt.kind) + "@" + str(tt.global_position.snapped(Vector3.ONE)) + (" occ" if tt.occupant else "")) if tt else "null"])
		dev.log_line("  %s: chapter %d, hero in %s, cast %s" % [sq.id, d.state.chapter, (d.house().call("room_of", p.pawn.global_position) if _has_pawn() else "-"), cast_info])
		var key := ""
		var started := Time.get_ticks_msec()
		var ok := false
		var peak := 0.0 # interact lane: static memory peak while the quest runs (reported with its result)
		while Time.get_ticks_msec() - started < 45000: # wall clock: a slow solve step must not stretch it
			await dev.wait(0.3)
			peak = maxf(peak, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
			if d.dialogue.is_blocking():
				d.dialogue.dev_advance()
				continue
			if str(d.state.quests.get(str(sq.id), {}).get("status", "")) == "done":
				ok = true
				break
			var q: Dictionary = {}
			for a in d.active:
				if a.id == str(sq.id):
					q = a
			if q.is_empty():
				continue
			var o := d.current_objective(q)
			if "%d" % q.i != key:
				key = "%d" % q.i
				dev.log_line("  %s #%s %s  (static %.1f MB, peak so far %.1f)" % [sq.id, key, o.get("type", ""), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, peak])
			await _solve(q, o)
		dev.log_line("SIDE %s %s (static peak %.1f MB)" % [sq.id, "DONE" if ok else "STUCK", peak])
		if ok:
			done += 1
	dev.log_line("SIDE RESULT %d / %d" % [done, all.size()])
	if done < all.size():
		dev.exit_code = 6


# --- budget: memory at each chapter start (story mode), against a story limit --------------------

func budget(the_dev: Node) -> void:
	dev = the_dev
	var limit := float(dev.args.get("limit", "175"))
	var chapters := str(dev.args.get("chapters", "1+2+3+4+5+6+7")).split("+")
	var worst := 0.0
	dev.log_line("STORY BUDGET boot static %.1f MB" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	for c in chapters:
		var st := StoryState.new()
		st.slot = SLOT
		st.chapter = int(c)
		var ch := StoryData.chapter(st.chapter)
		st.room = str(ch.get("start", "hallway.spawn")).get_slice(".", 0)
		st.marker = str(ch.get("start", "hallway.spawn"))
		st.toys_unlocked = ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"]
		st.save()
		StoryState.set_current(null)
		StoryLaunch.start(SLOT, false)
		await dev.wait(0.5)
		await _attach()
		# play the opening (title, dialogue, cutscene) and stand there a moment
		var t := 0.0
		while t < 12.0:
			await dev.wait(0.5)
			t += 0.5
			if d.dialogue.is_blocking():
				d.dialogue.dev_advance()
			if d.cutscene and d.cutscene._i >= 0:
				d.cutscene._end()
		dev.ws_now()
		var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		var vid := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
		worst = maxf(worst, mem)
		dev.log_line("STORY BUDGET ch%s: static %.1f MB  ws %.0f MB  vid %.0f MB  nodes %d" % [c, mem, dev.ws_mb, vid, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	var ok := worst <= limit
	dev.log_line("STORY BUDGET RESULT: worst static %.1f MB / %.1f  %s" % [worst, limit, "PASS" if ok else "FAIL"])
	if not ok:
		dev.exit_code = 4


# --- mem: what each story script / data file costs in static memory (loaded one by one, at boot) ---

func mem(the_dev: Node) -> void:
	dev = the_dev
	var keep: Array = []
	var paths: Array = []
	for dir in ["res://src/story/", "res://src/story/ui/"]:
		var da := DirAccess.open(dir)
		for f in da.get_files():
			if f.ends_with(".gd"):
				paths.append(dir + f)
	paths.sort()
	var total := 0.0
	for pth in paths:
		var m0 := Performance.get_monitor(Performance.MEMORY_STATIC)
		keep.append(load(pth))
		var dm := (Performance.get_monitor(Performance.MEMORY_STATIC) - m0) / 1048576.0
		total += dm
		dev.log_line("STORY MEM %-48s %6.2f MB" % [pth, dm])
	dev.log_line("STORY MEM scripts total %.2f MB" % total)
	var m1 := Performance.get_monitor(Performance.MEMORY_STATIC)
	for i in range(1, StoryData.chapter_count() + 1):
		StoryData.chapter(i)
	var m2 := Performance.get_monitor(Performance.MEMORY_STATIC)
	StoryData.dialogue("c1_wake")
	StoryData.dialogue("zzz_missing")
	var m3 := Performance.get_monitor(Performance.MEMORY_STATIC)
	dev.log_line("STORY MEM all chapters %.2f MB, all dialogue %.2f MB" % [(m2 - m1) / 1048576.0, (m3 - m2) / 1048576.0])


# --- medals: a challenge (side quest with "medals") played twice, then retried from the journal ----------------

func medals(the_dev: Node) -> void:
	dev = the_dev
	var id := str(dev.args.get("only", "s_trials"))
	var sq := StoryData.quest(id)
	var st := StoryState.new()
	st.slot = SLOT
	st.chapter = int(sq.get("chapter", 1))
	st.room = str(sq.get("room", "bedroom"))
	st.marker = str(sq.get("start", st.room + ".start"))
	st.toys_unlocked = ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"]
	for q in StoryData.chapter(st.chapter).get("quests", []):
		st.quests[str(q.id)] = {"status": "done", "obj": 99}
	st.save()
	StoryState.set_current(null)
	StoryLaunch.start(SLOT, false)
	await dev.wait(0.5)
	await _attach()
	await dev.wait(1.0)
	var ok := true
	for run in 2:
		if run == 0:
			if not d.state.quests.has(id):
				d._start_quest(id)
		else:
			await _be("trooper") # out of the toy first: an unpiloted plane keeps flying through the rooms
			d.retry_challenge(id)
		await _play_side(id, false)
		await _be("trooper")
		var rec: Dictionary = (d.state.flags.get("challenges", {}) as Dictionary).get(id, {})
		dev.log_line("MEDALS run %d: %s" % [run + 1, rec])
		if int(rec.get("tries", 0)) != run + 1 or not rec.has("best"):
			ok = false
	await dev.wait(1.0)
	await dev.shot("medals_01_toast")
	var spot: Variant = _ia().call("find", st.room + ".retry_" + id)
	dev.log_line("MEDALS retry spot %s" % spot)
	if sq.has("start") and spot == null:
		ok = false
	m.toggle_pause(p)
	await dev.wait(0.4)
	var pm: Node = m.get("_pause_menu")
	pm.call("_open_sub", StoryJournal.new())
	await dev.wait(0.3)
	var j: StoryJournal = pm.get("_sub")
	j._set_tab(1)
	await dev.wait(0.4)
	await dev.shot("medals_02_journal")
	dev.log_line("MEDALS RESULT %s" % ("PASS" if ok else "FAIL"))
	if not ok:
		dev.exit_code = 6


func _play_side(id: String, slow: bool) -> void:
	var key := ""
	var t0 := 0.0
	while t0 < 40.0:
		await dev.wait(0.3)
		t0 += 0.3
		if d.dialogue.is_blocking():
			d.dialogue.dev_advance()
			continue
		if str(d.state.quests.get(id, {}).get("status", "")) == "done":
			return
		var q: Dictionary = {}
		for a in d.active:
			if a.id == id:
				q = a
		if q.is_empty():
			continue
		var o := d.current_objective(q)
		if "%d" % q.i != key:
			key = "%d" % q.i
			if slow and str(o.get("type", "")) in ["race", "timed"]:
				await dev.wait(3.0) # a slower second run: the best stays the first one
		await _solve(q, o)


# --- reach dump: the world the static story checker reads (tools/story/reach_check.py) ----------------
# Headless only: tools/shot.ps1 -Scenario story_reach -Headless -Timeout 600
# Builds the apartment (every room pinned, household objects on) on Low (quality 0) and High (2) and writes
# tools/story/reach_world.json: room transforms, every house / story marker in world space, the walkable
# nav mesh (world space, per room) and every live Interactable (focus, reach, requirement...) with the
# stand points a player could use around it (closest nav points on a ring, eye -> focus distance and line of
# sight, as Interact._find_target / _visible_from measure them). Nothing is played: the checker does the rest.

const REACH_DIRS := ["res://src/map", "res://src/interact"]


static func reach_source_hash() -> String:
	var files: Array = []
	var stack: Array = REACH_DIRS.duplicate()
	while not stack.is_empty():
		var dir: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			stack.append(dir.path_join(sub))
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				files.append(dir.path_join(f).trim_prefix("res://"))
	files.sort()
	var acc := ""
	for f: String in files:
		acc += FileAccess.get_md5("res://" + f)
	return acc.md5_text()


static func _r3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


func reach(the_dev: Node) -> void:
	dev = the_dev
	var out := {"version": 1, "source_hash": reach_source_hash(), "quality": {}}
	var path := str(dev.args.get("out", ProjectSettings.globalize_path("res://tools/story/reach_world.json")))
	for qs in str(dev.args.get("qualities", "0+2")).split("+"):
		Settings.quality = int(qs)
		var mm: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true,
			"house_start": "hallway", "house_toys": false, "time_limit": 99999.0, "score_limit": 999999})
		var h: House = mm.house
		for rid in h.recs:
			h.preload_room(rid)
		var t := 0.0
		while t < 120.0 and not (h.rooms_loaded.size() == h.recs.size() and h.nav_ready_for(h.recs.keys())):
			await dev.wait(0.5)
			t += 0.5
		await dev.wait(1.5)
		dev.log_line("REACH quality %s: rooms %s, nav %s after %.0f s" % [qs, str(h.rooms_loaded.keys()), str(h._nav.keys()), t])
		out.quality[qs] = _reach_dump(mm, h)
		dev.log_line("REACH quality %s: %d objects, %d markers" % [qs, (out.quality[qs].objects as Dictionary).size(), (out.quality[qs].markers as Dictionary).size()])
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		dev.log_line("REACH cannot write " + path)
		dev.exit_code = 6
		return
	f.store_string(JSON.stringify(out))
	f.close()
	dev.log_line("REACH wrote " + path)


func _reach_dump(mm: Match, h: House) -> Dictionary:
	var rooms := {}
	for rid: String in h.recs:
		var xf: Transform3D = h.recs[rid].xform
		rooms[rid] = {"origin": _r3(xf.origin), "yaw": snappedf(rad_to_deg(xf.basis.get_euler().y), 0.01), "size": _r3(h.recs[rid].size)}
	var markers := {}
	for name: String in h.marker_names():
		markers[name] = _r3(h.marker(name).origin)
	var story_markers := {}
	for name: String in StoryMarkers.M:
		var rid := name.get_slice(".", 0)
		if h.recs.has(rid):
			story_markers[name] = _r3((h.recs[rid].xform as Transform3D) * StoryMarkers.get_xform(name).origin)
	var nav := {}
	for rid: String in h._nav:
		var reg := h._nav[rid] as NavigationRegion3D
		var nm := reg.navigation_mesh
		var xf := reg.global_transform
		var verts: Array = []
		for v in nm.get_vertices():
			verts.append(_r3(xf * v))
		var polys: Array = []
		for i in nm.get_polygon_count():
			polys.append(Array(nm.get_polygon(i)))
		nav[rid] = {"verts": verts, "polys": polys}
	var map := mm.get_world_3d().navigation_map
	var space := mm.get_world_3d().direct_space_state
	var objects := {}
	for id: String in Interact.live_ids():
		var n = Interact.find(id)
		if n == null:
			continue
		var fp: Vector3 = n.focus_global()
		var rec := {"cls": str(n.get_script().resource_path).get_file().get_basename(), "pos": _r3(n.global_position), "focus": _r3(fp),
			"reach": n.reach, "radius": n.target_radius, "prio": n.priority, "requires": n.requires, "container": n.container,
			"lock_parent": n.lock_parent, "verb": n.primary_verb(), "targetable": n.targetable(), "hold": n.hold_time,
			"room": h.room_of(n.global_position)}
		var seen := {}
		var samples: Array = []
		for r in [0.0, 1.5, 3.0, 4.5, 6.0, 8.0, 10.0, 12.0, 14.0]:
			if r > n.reach + 2.5:
				break
			var steps := 1 if r == 0.0 else 12
			for k in steps:
				var a := TAU * float(k) / float(steps)
				for qy in [fp.y - 0.9, fp.y - 5.0, fp.y - 10.0, 0.0]:
					if qy < -0.5:
						continue
					var c := NavigationServer3D.map_get_closest_point(map, Vector3(fp.x + cos(a) * r, qy, fp.z + sin(a) * r))
					var key := c.snapped(Vector3.ONE * 0.25)
					if seen.has(key):
						continue
					seen[key] = true
					var eye := c + Vector3.UP * 0.9
					var d := eye.distance_to(fp)
					if d > n.reach + 2.5:
						continue
					var rq := PhysicsRayQueryParameters3D.create(eye, fp, Layers.WORLD)
					var hit := space.intersect_ray(rq)
					var los: bool = hit.is_empty() or n.owns_collider(hit.collider) or (hit.position as Vector3).distance_to(fp) < n.target_radius + 0.6
					samples.append([snappedf(c.x, 0.01), snappedf(c.y, 0.01), snappedf(c.z, 0.01), 1 if los else 0])
		rec["samples"] = samples
		objects[id] = rec
	return {"rooms": rooms, "markers": markers, "story_markers": story_markers, "nav": nav, "objects": objects}
