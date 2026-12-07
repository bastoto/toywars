extends Node
## Scripted scenarios for visual + functional checks. Each sc_<name>(dev) is a coroutine.


## Overview of the room and the trooper from several angles.
func sc_room(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	await dev.wait(1.0)
	dev.camera_at(0, Vector3(66, 70, 52), Vector3(-10, 5, -10))
	await dev.wait(0.6)
	await dev.shot("room_overview_se")
	dev.camera_at(0, Vector3(-66, 60, -50), Vector3(20, 0, 20))
	await dev.wait(0.4)
	await dev.shot("room_overview_nw")
	dev.camera_at(0, Vector3(0, 12, 40), Vector3(0, 30, -56))
	await dev.wait(0.4)
	await dev.shot("room_window")
	var p := m.local_participants()[0]
	var t := p.trooper
	var tp := t.global_position
	var fwd := -t.global_basis.z
	dev.camera_at(0, tp + fwd * 3.2 + Vector3(1.2, 1.4, 0), tp + Vector3(0, 1.0, 0))
	await dev.wait(0.4)
	await dev.shot("trooper_closeup")
	dev.camera_release(0)
	await dev.wait(0.3)
	await dev.shot("trooper_tps")
	p.camera_fps = true
	await dev.wait(0.3)
	await dev.shot("trooper_fps")


func _toy(m: Match, kind: String, index := 0) -> Pawn:
	var found: Array = []
	for n in m.get_tree().get_nodes_in_group("toys"):
		if (n as Pawn).kind == kind:
			found.append(n)
	return found[index] if index < found.size() else null


func _teleport(p: Pawn, pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()


## Close-up portraits of every toy (asleep), from a 3/4 front angle.
func sc_toys(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	await dev.wait(0.8)
	for kind in ToyRegistry.available():
		var toy := _toy(m, kind)
		if toy == null:
			continue
		var fwd := -toy.global_basis.z
		var right := toy.global_basis.x
		var h := toy.tps_pivot.y * 0.55
		var size := maxf(toy.tps_distance * 0.75, 6.0)
		var from := toy.global_position + fwd * size + right * size * 0.6 + Vector3.UP * (h + size * 0.25)
		dev.camera_at(0, from, toy.global_position + Vector3.UP * h)
		await dev.wait(0.35)
		await dev.shot("toy_" + kind)


## Trooper possesses the tank, drives, turns the turret and fires; then the plane takes off.
func sc_possess(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	var tank := _toy(m, "tank")
	_teleport(p.trooper, tank.global_position + tank.global_basis.x * 3.5)
	rc.set_aim(tank.rotation.y + 0.6, -0.1)
	await dev.wait(0.5)
	await dev.shot("possess_prompt")
	rc.state.possess = true
	await dev.wait(0.4)
	dev.log_line("pawn after possess: %s" % p.pawn.kind)
	await dev.shot("possess_tank_tps")
	rc.state.move = Vector2(0.3, 1)
	await dev.wait(1.5)
	rc.state.move = Vector2.ZERO
	rc.set_aim(tank.rotation.y + 1.2, 0.05)
	await dev.wait(0.6)
	rc.state.fire = true
	await dev.wait(0.15)
	rc.state.fire = false
	await dev.wait(0.25)
	await dev.shot("tank_fire")
	await dev.wait(0.6)
	await dev.shot("tank_impact")
	p.camera_fps = true
	await dev.wait(0.3)
	await dev.shot("tank_fps")
	p.camera_fps = false
	rc.state.possess = true
	await dev.wait(0.6)
	dev.log_line("pawn after eject: %s" % p.pawn.kind)
	await dev.shot("tank_eject")
	# plane
	var plane := _toy(m, "plane", 1)
	_teleport(p.trooper, plane.global_position + plane.global_basis.x * 3.0)
	await dev.wait(0.3)
	rc.state.possess = true
	await dev.wait(0.3)
	dev.log_line("pawn now: %s" % p.pawn.kind)
	rc.set_aim(plane.rotation.y, 0.35)
	rc.state.move = Vector2(0, 1)
	await dev.wait(2.5)
	await dev.shot("plane_takeoff")
	rc.set_aim(plane.rotation.y + 1.5, 0.1)
	rc.state.fire = true
	await dev.wait(1.5)
	await dev.shot("plane_turn_fire")
	rc.state.fire = false
	dev.log_line("plane pos %s hp %.0f" % [p.pawn.global_position, p.pawn.health])
	# racer
	var racer := _toy(m, "racer")
	if p.pawn != p.trooper:
		rc.state.possess = true
		await dev.wait(0.5)
	_teleport(p.trooper, racer.global_position + racer.global_basis.x * 3.0)
	await dev.wait(0.3)
	rc.state.possess = true
	await dev.wait(0.3)
	rc.set_aim(racer.rotation.y, -0.15)
	rc.state.move = Vector2(0, 1)
	rc.state.sprint = true
	await dev.wait(1.2)
	await dev.shot("racer_drive")
	dev.log_line("racer speed %.1f" % p.pawn.velocity.length())


## Bots fight on their own (team battle). The local player is a parked, invulnerable spectator.
func sc_bots(dev: Node) -> void:
	var dur := float(dev.args.get("dur", "40"))
	var m: Match = await dev.start_match({"mode": str(dev.args.get("mode", "tdm")), "bots": int(dev.args.get("n", "10")), "bot_skill": 0.6})
	var me := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(me)
	me.trooper.invulnerable_time = 9999.0
	_teleport(me.trooper, Vector3(0, 0.5, -54))
	Engine.time_scale = float(dev.args.get("speed", "1"))
	var possessions := {}
	var t := 0.0
	var shot_i := 0
	var cams := [
		[Vector3(66, 70, 52), Vector3(-10, 5, -10)],
		[Vector3(-66, 60, -50), Vector3(20, 0, 20)],
		[Vector3(0, 85, 0.1), Vector3(0, 0, 0)],
	]
	while t < dur:
		await dev.wait(1.0)
		t += 1.0 * Engine.time_scale
		me.trooper.invulnerable_time = 9999.0 if me.trooper else 0.0
		for p in m.participants:
			if p.is_bot and p.pawn and p.pawn.is_toy:
				possessions[p.pawn.kind] = possessions.get(p.pawn.kind, 0) + 1
		if int(t) % 10 == 0 or t >= dur:
			var c: Array = cams[shot_i % cams.size()]
			dev.camera_at(0, c[0], c[1])
			await dev.wait(0.2)
			await dev.shot("bots_%02d" % shot_i)
			dev.log_line("t=%.0f fps=%d  %s | %s" % [t, Engine.get_frames_per_second(), m.mode.hud_text(me), m.mode.status_text(me)])
			shot_i += 1
	Engine.time_scale = 1.0
	var lines: Array[String] = []
	for p in m.participants:
		lines.append("%s team=%d k=%d d=%d pawn=%s" % [p.name, p.team, p.kills, p.deaths, p.pawn.kind if p.pawn else "-"])
	dev.log_line("\n".join(lines))
	dev.log_line("score: %s  possession-seconds: %s" % [m.mode.hud_text(me), possessions])
	# follow a bot in third person for a final gameplay-like shot
	for p in m.participants:
		if p.is_bot and p.pawn:
			m.views[0].rig.participant = p
			break
	dev.camera_release(0)
	await dev.wait(0.5)
	await dev.shot("bots_follow")


## Online client: joins a server on localhost, walks and shoots, takes screenshots.
## Run with tools/nettest.ps1 (starts a headless dedicated server first).
func sc_netclient(dev: Node) -> void:
	var port := int(dev.args.get("port", "24690"))
	Net.join("127.0.0.1", port)
	var t := 0.0
	while t < 20.0 and (Game.match_node == null or Game.match_node.views.is_empty()):
		await dev.wait(0.25)
		t += 0.25
	var m := Game.match_node
	if m == null or m.views.is_empty():
		dev.log_line("FAIL: did not join (status: %s)" % Net.last_error)
		return
	dev.log_line("joined after %.1fs as pid %d" % [t, Net.my_pid])
	await dev.wait(2.0)
	var p := m.get_participant(Net.my_pid)
	dev.log_line("participants=%d pawns=%d my pawn=%s" % [m.participants.size(), m.pawns_root.get_child_count(), p.pawn.kind if p and p.pawn else "none"])
	await dev.shot("net_spawn")
	var rc: RemoteController = dev.script_controller(p)
	var start: Vector3 = p.pawn.global_position if p.pawn else Vector3.ZERO
	rc.state.move = Vector2(0, 1)
	rc.state.sprint = true
	await dev.wait(2.0)
	rc.state.move = Vector2.ZERO
	rc.state.sprint = false
	var moved: float = start.distance_to(p.pawn.global_position) if p.pawn else -1.0
	dev.log_line("moved %.1f units over the network" % moved)
	rc.state.fire = true
	await dev.wait(0.5)
	await dev.shot("net_fire")
	rc.state.fire = false
	# watch the bots for a while from above
	await dev.wait(6.0)
	dev.camera_at(0, Vector3(0, 85, 0.1), Vector3.ZERO)
	await dev.wait(0.3)
	await dev.shot("net_overview")
	dev.camera_release(0)
	var alive_bots := 0
	for q in m.participants:
		if q.is_bot and q.pawn:
			alive_bots += 1
	dev.log_line("score: %s | bots with pawns: %d | pawns: %d" % [m.mode.hud_text(p), alive_bots, m.pawns_root.get_child_count()])


## Room editor: place things, save, then test-play the saved room.
func sc_editor(dev: Node) -> void:
	get_tree().change_scene_to_file("res://src/editor/room_editor.tscn")
	await dev.wait(1.2)
	var ed := get_tree().current_scene
	ed.set("_mouse_mode", false)
	await dev.shot("editor_start")
	ed.call("_clear")
	await dev.wait(0.3)
	var place := func(item: String, pos: Vector3, rot := 0.0) -> void:
		ed.call("_select_palette", ed.get("_palette_flat").find(item))
		ed.set("_cursor_pos", pos)
		ed.set("_rot", rot)
		await dev.frames(2)
		ed.call("_place_new")
	await place.call("spawn:0", Vector3(-50, 0, -40))
	await place.call("spawn:0", Vector3(-44, 0, -44))
	await place.call("spawn:1", Vector3(50, 0, 40), 180.0)
	await place.call("spawn:1", Vector3(44, 0, 44), 180.0)
	await place.call("castle", Vector3(0, 0, 0))
	await place.call("track", Vector3(-30, 0, 10), 90.0)
	await place.call("bookshelf", Vector3(30, 0, -20), 45.0)
	await place.call("rug", Vector3(20, 0, 25))
	await place.call("toy:tank", Vector3(-20, 0, -20), 45.0)
	await place.call("toy:plane", Vector3(20, 0, -40))
	await place.call("toy:teddy", Vector3(-10, 0, 30))
	await place.call("toy:racer", Vector3(35, 0, 10), -90.0)
	await place.call("flag:0", Vector3(-55, 0, -48))
	await place.call("flag:1", Vector3(55, 0, 48))
	await place.call("hill", Vector3(0, 12.2, 0))
	ed.call("_cycle_wallpaper")
	await dev.wait(0.6)
	ed.set("_cam_dist", 150.0)
	await dev.wait(0.3)
	await dev.shot("editor_custom")
	(ed.get("_name_edit") as LineEdit).text = "test arena"
	ed.call("_save")
	dev.log_line("saved rooms: %s" % str(MapLibrary.saved_rooms()))
	Game.start_match({"mode": "koth", "bots": 6, "map": "test_arena", "stay_after_end": true})
	while Game.match_node == null or not Game.match_node.is_node_ready():
		await get_tree().process_frame
	await dev.wait(8.0)
	dev.camera_at(0, Vector3(55, 60, 45), Vector3(0, 0, 0))
	await dev.wait(0.3)
	await dev.shot("editor_room_in_game")
	dev.log_line("in-game: %s" % Game.match_node.mode.hud_text(Game.match_node.participants[0]))


## Main menu panels.
func sc_menu(dev: Node) -> void:
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
	await dev.wait(1.5)
	await dev.shot("menu_home")
	var menu := get_tree().current_scene
	menu.call("_open_setup", 2, "")
	await dev.wait(0.4)
	await dev.shot("menu_setup")
	menu.call("show_panel", "settings")
	await dev.wait(0.4)
	await dev.shot("menu_settings")
	if menu.get("_panels").has("online"):
		menu.call("show_panel", "online")
		await dev.wait(0.4)
		await dev.shot("menu_online")


## 2- and 4-player split-screen with bots.
func sc_split(dev: Node) -> void:
	var n := int(dev.args.get("players", "2"))
	var locals: Array = []
	for i in n:
		locals.append({"name": "Player %d" % (i + 1), "device": i - 1, "team": i % 2})
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 6, "locals": locals})
	await dev.wait(0.5)
	# put player 2 in a toy to show different HUDs
	var p2 := m.local_participants()[1]
	var rc: RemoteController = dev.script_controller(p2)
	var tank := _toy(m, "tank")
	_teleport(p2.trooper, tank.global_position + tank.global_basis.x * 3.5)
	await dev.wait(0.3)
	rc.state.possess = true
	await dev.wait(4.0)
	await dev.shot("split_%d" % n)


## Trooper walks, jumps and fires; checks movement actually happens.
func sc_move(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	var start := p.trooper.global_position
	rc.state.move = Vector2(0, 1)
	rc.state.sprint = true
	await dev.wait(1.0)
	rc.state.jump = true
	await dev.wait(0.3)
	await dev.shot("move_jump")
	rc.state.jump = false
	rc.state.fire = true
	await dev.wait(0.6)
	await dev.shot("move_fire")
	rc.state.fire = false
	rc.state.move = Vector2.ZERO
	dev.log_line("moved %.2f units, ammo %d" % [start.distance_to(p.trooper.global_position), p.trooper.ammo])
	rc.state.alt_fire = true
	await dev.wait(0.1)
	rc.state.alt_fire = false
	await dev.wait(2.0)
	await dev.shot("move_grenade")
