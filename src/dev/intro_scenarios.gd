extends Node
## Dev scenarios for the team intro (src/intro/team_intro.gd, docs/INTRO.md). Called from scenarios.gd.


func _until(dev: Node, it: TeamIntro, at: float) -> void:
	var t0 := Time.get_ticks_msec()
	while is_instance_valid(it) and not it.done and it.t < at and Time.get_ticks_msec() - t0 < 20000:
		await dev.frames(1)


## Waits (real time, at most `max_s`) until the match's intro hold is over.
func _hold_over(dev: Node, m: Match, max_s := 30.0) -> void:
	var t0 := Time.get_ticks_msec()
	while m.intro_hold > 0.0 and Time.get_ticks_msec() - t0 < max_s * 1000.0:
		await dev.frames(1)


func _snap(dev: Node, tag: String) -> void:
	var s: Dictionary = dev.snapshot()
	dev.log_line("INTRO %-14s %s" % [tag, dev.fmt_snapshot(s)])


## The whole cinematic with stills, the match start (clock untouched, stage freed), then a second match
## skipped with a pad button and a key.
func sc_intro(dev: Node) -> void:
	var mode := str(dev.args.get("mode", "ctf"))
	var tl := 600.0
	var players := int(dev.args.get("players", "1"))
	var cfg := {"mode": mode, "bots": 9, "intro": true, "time_limit": tl}
	if players > 1:   # local split-screen: the intro plays once, full-screen, before the panes split
		var locals: Array = []
		for i in players:
			locals.append({"name": "P%d" % (i + 1), "device": i - 1, "team": i % 2})
		cfg["locals"] = locals
	var m: Match = await dev.start_match(cfg)
	var it := m.intro as TeamIntro
	var ok := true
	if it == null:
		dev.log_line("INTRO FAIL: no intro in a %s match" % mode)
		dev.exit_code = 1
		return
	for team in 2:
		var ks: Array = []
		for c: IntroCast in it._casts[team]:
			ks.append(c.kind)
		dev.log_line("INTRO team %d lineup: %s" % [team, ks])
	var map_kinds := {}
	for td in m.info.get("toys", []):
		map_kinds[str(td.type)] = true
	dev.log_line("INTRO map kinds: %s" % [map_kinds.keys()])
	_snap(dev, "start")
	var marks := [[0.95, "intro_1_green_wide"], [2.3, "intro_2_green_mid"], [3.7, "intro_3_green_close"],
		[4.7, "intro_4_orange_wide"], [6.3, "intro_5_orange_mid"], [7.6, "intro_6_orange_close"], [8.5, "intro_7_vs"]]
	for mk: Array in marks:
		await _until(dev, it, float(mk[0]))
		if float(mk[0]) < 8.0:
			if m.views.size() != 0:
				dev.log_line("INTRO FAIL: player views exist during the lineup")
				ok = false
			if m.elapsed > 0.0 or m.time_left != tl:
				dev.log_line("INTRO FAIL: the match clock ran during the intro (elapsed %.2f)" % m.elapsed)
				ok = false
		_snap(dev, str(mk[1]).substr(6))
		await dev.shot(str(mk[1]))
	await _hold_over(dev, m)
	dev.log_line("INTRO match started: hold %.2f, elapsed %.2f, time_left %.2f, views %d" % [m.intro_hold, m.elapsed, m.time_left, m.views.size()])
	if m.views.size() != m.local_participants().size() or m.time_left < tl - 0.1:
		dev.log_line("INTRO FAIL: views / clock wrong at the start")
		ok = false
	await dev.wait(0.5)
	await dev.shot("intro_8_fight")
	if dev.args.has("video"):   # Movie Maker recording: one intro and the first seconds of the fight
		await dev.wait(3.0)
		dev.log_line("INTRO CHECK %s" % ("OK" if ok else "FAILED"))
		return
	await dev.wait(1.0)
	_snap(dev, "match+1.5s")
	if is_instance_valid(it):
		dev.log_line("INTRO FAIL: the intro node outlived the start")
		ok = false
	var bots_moved := false
	var p0 := {}
	for p in m.participants:
		if p.is_bot and p.pawn:
			p0[p] = p.pawn.global_position
	await dev.wait(2.0)
	for p in p0:
		if is_instance_valid(p.pawn) and p.pawn.global_position.distance_to(p0[p]) > 0.5:
			bots_moved = true
	dev.log_line("INTRO bots moving after the start: %s" % bots_moved)
	_snap(dev, "match+3.5s")
	# second match: skip with a pad button (to the VS card), then a key (to the fight)
	await _to_menu(dev)
	var m2: Match = await dev.start_match({"mode": "tdm", "bots": 5, "intro": true, "time_limit": tl})
	var it2 := m2.intro as TeamIntro
	if it2 == null:
		dev.log_line("INTRO FAIL: no intro in the second match")
		ok = false
	else:
		await _until(dev, it2, 1.2)
		await _pad(dev, JOY_BUTTON_A)
		dev.log_line("INTRO after pad skip: t %.2f (VS card from %.2f)" % [it2.t, TeamIntro.SHOT_LEN * 2.0])
		if it2.t < TeamIntro.SHOT_LEN * 2.0:
			dev.log_line("INTRO FAIL: the pad button did not skip to the VS card")
			ok = false
		await dev.shot("intro_9_skipped_vs")
		await _key(dev, KEY_SPACE)
		await dev.frames(3)
		dev.log_line("INTRO after key skip: done %s, hold %.2f, views %d" % [it2.done if is_instance_valid(it2) else true, m2.intro_hold, m2.views.size()])
		if m2.intro_hold > 0.0:
			dev.log_line("INTRO FAIL: the key did not start the match")
			ok = false
	await dev.wait(1.5)
	_snap(dev, "match2+1.5s")
	dev.log_line("INTRO CHECK %s" % ("OK" if ok else "FAILED"))
	if not ok:
		dev.exit_code = 1


## Close-ups of every kind with its team accessory, mid-pose (clock frozen), green then orange.
func sc_intro_kinds(dev: Node) -> void:
	var sets := [[["teddy", "doll", "robot", "dino", "knight"], ["monkey", "ninja", "pirate", "tank", "plane"]],
		[["racer", "knight", "teddy", "ninja", "doll"], ["plane", "tank", "dino", "robot", "monkey"]]]
	var run := 0
	for s: Array in sets:
		var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "intro": true, "intro_kinds": s})
		var it := m.intro as TeamIntro
		if it == null:
			dev.log_line("INTRO FAIL: no intro")
			dev.exit_code = 1
			return
		for team in 2:
			await _until(dev, it, TeamIntro.SHOT_LEN * team + 0.7)
			if run == 0:
				await dev.shot("lineup_%d_wide" % team)
			await _until(dev, it, TeamIntro.SHOT_LEN * team + 2.0)
			it.dev_freeze = true
			for c: IntroCast in it._casts[team]:
				if run == 1 and c.kind != "racer" and team == 0:
					continue
				if run == 1 and team == 1:
					continue
				var pw := c.pawn
				var fwd := -pw.global_basis.z
				var right := pw.global_basis.x
				var sz := pw.anim_size
				var h := sz * 0.55
				it.dev_cam = {"from": pw.global_position + fwd * sz * 1.25 + right * sz * 0.55 + Vector3.UP * h * 1.1, "to": pw.global_position + Vector3.UP * h}
				await dev.frames(3)
				await dev.shot("kind_%s_%d" % [c.kind, team])
				it.dev_cam = {"from": pw.global_position - fwd * sz * 1.2 + right * sz * 0.5 + Vector3.UP * h * 1.2, "to": pw.global_position + Vector3.UP * h}
				await dev.frames(3)
				await dev.shot("kind_%s_%d_back" % [c.kind, team])
			it.dev_cam = {}
			if run == 0:
				await dev.frames(2)
				await dev.shot("lineup_%d_frozen" % team)
			it.dev_freeze = false
		it.finish_now()
		await dev.wait(0.5)
		await _to_menu(dev)
		run += 1


func _to_menu(dev: Node) -> void:
	Game.go_to_menu()
	var guard := 0
	while Game.match_node != null and guard < 600:
		guard += 1
		await dev.frames(1)
	await dev.wait(0.8)


func _pad(dev: Node, b: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = b
	e.pressed = true
	Input.parse_input_event(e)
	await dev.wait(0.05)
	var r := InputEventJoypadButton.new()
	r.device = 0
	r.button_index = b
	r.pressed = false
	Input.parse_input_event(r)
	await dev.frames(2)


func _key(dev: Node, k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await dev.wait(0.05)
	var r := e.duplicate() as InputEventKey
	r.pressed = false
	Input.parse_input_event(r)
	await dev.frames(2)


## What the intro leaves behind: a running match without intro (baseline), then an intro played on top of it
## and freed; logs static memory and the caches it could grow (fonts, sfx, MeshGen, Mats, rigs).
func sc_intro_mem(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "intro": false})
	await dev.wait(3.0)
	_mem(dev, "A match, no intro")
	var sizes0 := TeamIntro._font_sizes()
	var vp := SubViewport.new()
	vp.own_world_3d = true
	add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	var cs: Array = []
	var i := 0
	for k in ToyRegistry.available():
		var c := IntroCast.spawn(k, 0, Teams.color_of(0), root, Transform3D(Basis.IDENTITY, Vector3(i * 8.0, 0, 0)))
		cs.append(c)
		i += 1
	await dev.frames(4)
	_mem(dev, "T 11 toys built")
	for c: IntroCast in cs:
		c.free_actor()
	vp.queue_free()
	await dev.frames(4)
	_mem(dev, "T toys freed")
	m._start_intro(0.0)
	var it := m.intro as TeamIntro
	await dev.frames(2)
	_mem(dev, "B intro built")
	await _until(dev, it, 3.0)
	_mem(dev, "C green shot")
	await _until(dev, it, 7.0)
	_mem(dev, "D orange shot")
	await _until(dev, it, 8.5)
	_mem(dev, "E vs card")
	var added: Array = []
	for k in TeamIntro._font_sizes():
		if not sizes0.has(k):
			added.append(k)
	dev.log_line("MEM font size caches added by the intro (before the drop): %s" % [added])
	it.finish_now()
	await dev.wait(3.0)
	_mem(dev, "F 3 s after")
	await dev.wait(3.0)
	_mem(dev, "G 6 s after")


func _mem(dev: Node, tag: String) -> void:
	var f := UiTheme.font() as FontFile
	var sizes := 0
	var texs := 0
	if f:
		for c in f.get_cache_count():
			for sz in f.get_size_cache_list(c):
				sizes += 1
				texs += f.get_texture_count(c, sz)
	dev.log_line("MEM %-18s mem=%.2f vid=%.1f objs=%d nodes=%d res=%d | font sizes %d textures %d | sfx %d meshgen %d mats %d rigs %d" % [tag,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		sizes, texs, dev._sfx_stream_count(), MeshGen._cache.size(), Mats._cache.size(), RigSkin._cache.size()])


## Online client (tools/nettest.ps1 -Scenario intro_net): joins the dedicated server during its intro hold,
## plays the rest of the cinematic in step with it, and starts with everyone when the server's hold ends.
func sc_intro_net(dev: Node) -> void:
	var port := int(dev.args.get("port", "24690"))
	Net.join("127.0.0.1", port)
	var t := 0.0
	while t < 20.0 and (Game.match_node == null or not Game.match_node.is_node_ready()):
		await dev.wait(0.1)
		t += 0.1
	var m := Game.match_node
	if m == null:
		dev.log_line("INTRO NET FAIL: did not join (%s)" % Net.last_error)
		dev.exit_code = 1
		return
	var t1 := Time.get_ticks_msec()
	while not m._intro_seen and Time.get_ticks_msec() - t1 < 10000:
		await dev.frames(1)
	var it := m.intro as TeamIntro
	dev.log_line("INTRO NET joined after %.1f s: server hold %.2f, intro %s at t=%.2f, views %d" % [t, m.intro_hold,
		"playing" if it else "none", it.t if it else -1.0, m.views.size()])
	var ok := true
	if it:
		await dev.wait(1.2)   # (the loading card fades out first)
		await dev.shot("intro_net_client")
		if m.views.size() != 0 and it.t < TeamIntro.SHOT_LEN * 2.0:
			dev.log_line("INTRO NET FAIL: views shown during the lineup")
			ok = false
	var t0 := Time.get_ticks_msec()
	await _hold_over(dev, m, 40.0)
	dev.log_line("INTRO NET server hold ended after %.2f s more; intro done %s, views %d, elapsed %.2f, time_left %.1f" % [
		(Time.get_ticks_msec() - t0) / 1000.0, (not is_instance_valid(it)) or it.done, m.views.size(), m.elapsed, m.time_left])
	if m.views.is_empty():
		ok = false
	await dev.wait(3.0)
	var p := m.get_participant(Net.my_pid)
	var moved := 0.0
	if p and p.pawn:
		var rc: RemoteController = dev.script_controller(p)
		var start := p.pawn.global_position
		rc.state.move = Vector2(0, 1)
		await dev.wait(1.5)
		rc.state.move = Vector2.ZERO
		moved = start.distance_to(p.pawn.global_position)
	dev.log_line("INTRO NET after the start: moved %.1f units, elapsed %.1f" % [moved, m.elapsed])
	if moved < 1.0 or m.elapsed <= 0.0:
		ok = false
	await dev.shot("intro_net_playing")
	dev.log_line("INTRO NET CHECK %s" % ("OK" if ok else "FAILED"))
	if not ok:
		dev.exit_code = 1
