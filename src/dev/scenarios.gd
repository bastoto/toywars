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


func _prop_near(m: Match, pos: Vector3, max_d := 12.0, min_mass := 0.0, max_mass := 999.0) -> PhysicsProp:
	var best: PhysicsProp = null
	var bd := max_d
	for v in m.props_by_id.values():
		if not is_instance_valid(v):
			continue
		var p := v as PhysicsProp
		var d := p.global_position.distance_to(pos)
		if d < bd and p.mass >= min_mass and p.mass <= max_mass:
			bd = d
			best = p
	return best


## Physics props: weights, bullets vs heavy/light objects, explosions on the shelf and castle.
func sc_physics(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	await dev.wait(1.0)
	var masses := {}
	for v in m.props_by_id.values():
		var pp := v as PhysicsProp
		var key := "%s/%s" % [pp.get_parent().get_meta("prop_type", pp.get_meta("prop_type", "?")), pp.kind]
		masses[key] = "%.2f kg" % pp.mass
	dev.log_line("props: %d  masses: %s" % [m.props_by_id.size(), str(masses)])
	# 1) rifle vs a heavy wooden block: should barely move
	var block := _prop_near(m, Vector3(52, 4, -12), 10.0, 2.0)
	var b0 := block.global_position
	_teleport(p.trooper, b0 + Vector3(-14, 0, 0))
	await dev.wait(0.3)
	var aim_dir := (block.global_position + Vector3.UP * 0.5) - (p.trooper.global_position + Vector3.UP * 1.6)
	rc.set_aim(Pawn.yaw_of(aim_dir), atan2(aim_dir.y, Vector2(aim_dir.x, aim_dir.z).length()))
	rc.state.fire = true
	await dev.wait(2.0)
	rc.state.fire = false
	await dev.wait(0.5)
	dev.log_line("block (%.1f kg) moved %.2f units after a rifle burst" % [block.mass, block.global_position.distance_to(b0)])
	# 2) rifle vs the light beach ball: should roll away
	var ball := _prop_near(m, Vector3(22, 6, 46), 10.0, 0.0, 1.0)
	if ball:
		var ball0 := ball.global_position
		var ball_mass := ball.mass
		_teleport(p.trooper, ball0 + Vector3(-16, 0, -6))
		await dev.wait(0.3)
		var bd := ball.global_position - (p.trooper.global_position + Vector3.UP * 1.6)
		rc.set_aim(Pawn.yaw_of(bd), atan2(bd.y, Vector2(bd.x, bd.z).length()))
		rc.state.fire = true
		await dev.wait(0.3)
		rc.state.fire = false
		await dev.wait(1.0)
		if is_instance_valid(ball):
			dev.log_line("ball (%.2f kg) moved %.2f units" % [ball_mass, ball.global_position.distance_to(ball0)])
		else:
			dev.log_line("ball (%.2f kg) popped" % ball_mass)
	# 3) tank shell into the bookshelf
	var tank := _toy(m, "tank", 1)
	_teleport(p.trooper, tank.global_position + tank.global_basis.x * 4.0)
	await dev.wait(0.3)
	rc.state.possess = true
	await dev.wait(0.4)
	var shelf_target := Vector3(65, 26, 14)
	dev.camera_at(0, Vector3(40, 30, 26), Vector3(62, 22, 14))
	await dev.wait(0.3)
	await dev.shot("phys_shelf_before")
	var sd := shelf_target - (tank.global_position + tank.tps_pivot)
	rc.set_aim(Pawn.yaw_of(sd), atan2(sd.y, Vector2(sd.x, sd.z).length()))
	await dev.wait(2.0)
	rc.state.fire = true
	await dev.wait(0.1)
	rc.state.fire = false
	await dev.wait(0.35)
	await dev.shot("phys_shelf_blast")
	await dev.wait(1.6)
	await dev.shot("phys_shelf_after")
	# 4) grenades into the castle
	rc.state.possess = true
	await dev.wait(0.5)
	_teleport(p.trooper, Vector3(30, 0.5, 12))
	await dev.wait(0.3)
	var cd := Vector3(30, 4, 30) - (p.trooper.global_position + Vector3.UP * 1.6)
	rc.set_aim(Pawn.yaw_of(cd), 0.35)
	dev.camera_at(0, Vector3(8, 22, 14), Vector3(30, 4, 30))
	await dev.wait(0.3)
	await dev.shot("phys_castle_before")
	for k in 2:
		p.trooper.grenade_cd = 0.0
		rc.state.alt_fire = true
		await dev.wait(0.1)
		rc.state.alt_fire = false
		await dev.wait(2.2)
	await dev.shot("phys_castle_after")
	var moving := 0
	for v in m.props_by_id.values():
		if is_instance_valid(v) and not (v as PhysicsProp).sleeping:
			moving += 1
	dev.log_line("props awake after blasts: %d, remaining: %d" % [moving, m.props_by_id.size()])
	# 5) destroy a toy: physical wreck + smoke
	var racer := _toy(m, "racer", 1)
	dev.camera_at(0, racer.global_position + Vector3(10, 7, 10), racer.global_position)
	racer.take_damage(9999.0, -1)
	await dev.wait(0.25)
	await dev.shot("phys_wreck")
	await dev.wait(1.5)
	await dev.shot("phys_wreck_smoke")


## Plane: take off, eject at altitude, open the parachute, steer down and land.
func sc_parachute(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	var plane := _toy(m, "plane", 1)
	_teleport(p.trooper, plane.global_position + plane.global_basis.x * 3.0)
	await dev.wait(0.3)
	rc.state.possess = true
	await dev.wait(0.3)
	rc.set_aim(plane.rotation.y + PI, 0.5)
	rc.state.move = Vector2(0, 1)
	await dev.wait(2.5)
	rc.set_aim(plane.rotation.y + PI + 1.2, 0.2)
	await dev.wait(1.0)
	dev.log_line("plane altitude %.1f" % plane.global_position.y)
	rc.state.move = Vector2.ZERO
	rc.state.possess = true
	await dev.wait(0.3)
	var tr := p.trooper as Trooper
	dev.log_line("ejected: pawn=%s y=%.1f vy=%.1f" % [p.pawn.kind, tr.global_position.y, tr.velocity.y])
	dev.camera_release(0)
	await dev.wait(0.6)
	await dev.shot("chute_freefall")
	var w := 0.0
	while w < 3.0 and tr.velocity.y > -8.0:
		await dev.wait(0.1)
		w += 0.1
	dev.log_line("falling: can open chute: %s (vy %.1f, y %.1f)" % [tr.can_open_chute(), tr.velocity.y, tr.global_position.y])
	await dev.shot("chute_freefall2")
	rc.state.jump = true
	await dev.wait(0.1)
	rc.state.jump = false
	await dev.wait(0.35)
	await dev.shot("chute_opening")
	await dev.wait(1.2)
	dev.log_line("chute state %d, fall speed %.1f" % [tr.chute_state, -tr.velocity.y])
	await dev.shot("chute_open")
	rc.state.move = Vector2(0.6, 1)
	await dev.wait(1.5)
	p.camera_fps = true
	await dev.wait(0.3)
	await dev.shot("chute_fps")
	p.camera_fps = false
	var t := 0.0
	while t < 20.0 and not tr.is_on_floor():
		await dev.wait(0.25)
		t += 0.25
	dev.log_line("landed after %.1fs, hp %.0f, chute %d" % [t, tr.health, tr.chute_state])
	rc.state.move = Vector2.ZERO
	await dev.wait(0.6)
	await dev.shot("chute_landed")
	await dev.wait(2.5)
	dev.camera_at(0, plane.global_position + Vector3(12, 10, 12), plane.global_position) if is_instance_valid(plane) else null
	await dev.shot("chute_plane_crash")


## Explosion frames on open floor (effect tuning).
func sc_fx(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	await dev.wait(0.5)
	var at := Vector3(6, 10, 6)
	dev.camera_at(0, Vector3(6, 15, -20), at + Vector3(0, 1, 0))
	await dev.wait(0.3)
	Fx.explosion(at, 6.5)
	var times := [0.05, 0.15, 0.3, 0.6, 1.2, 2.2]
	var last := 0.0
	for tt: float in times:
		await dev.wait(tt - last)
		last = tt
		await dev.shot("fx_%03d" % int(tt * 100))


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


## Beauty shots for the graphics pass: fixed cameras, HUD hidden. --views=a+b limits the set.
func sc_gfx(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	await dev.wait(1.2)
	for v in m.views:
		v.hud.visible = false
	var cams := {
		"gfx_overview": [Vector3(40, 72, 42), Vector3(-10, 4, -10)],
		"gfx_bed": [Vector3(-22, 30, 32), Vector3(-52, 14, 4)],
		"gfx_desk": [Vector3(30, 36, -18), Vector3(40, 28, -46)],
		"gfx_window": [Vector3(4, 20, -18), Vector3(4, 46, -56)],
		"gfx_floor": [Vector3(-4, 5, 30), Vector3(20, 3, -10)],
		"gfx_castle": [Vector3(12, 10, 52), Vector3(30, 6, 30)],
		"gfx_shelf": [Vector3(36, 30, 14), Vector3(66, 30, 14)],
		"gfx_door": [Vector3(30, 30, 10), Vector3(44, 40, 56)],
		"gfx_ceiling": [Vector3(10, 50, 40), Vector3(-18, 80, 6)],
	}
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--views="):
			only = a.substr(8)
	for k in cams:
		if only != "" and not (k.trim_prefix("gfx_") in only.split("+")):
			continue
		dev.camera_at(0, cams[k][0], cams[k][1])
		await dev.wait(0.5)
		await dev.shot(k)


## Game-mode objects: CTF flag + base, KOTH zone + crown.
func sc_gfxmodes(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "ctf", "bots": 0})
	await dev.wait(1.0)
	for v in m.views:
		v.hud.visible = false
	var fpos: Vector3 = m.info.flags[0].pos
	dev.camera_at(0, fpos + Vector3(7, 4.5, 7), fpos + Vector3(0, 3.5, 0))
	await dev.wait(0.6)
	await dev.shot("ctf_flag")
	dev.camera_at(0, fpos + Vector3(3, 6.5, 9), fpos + Vector3(0, 4.5, 0))
	await dev.wait(0.35)
	await dev.shot("ctf_flag_wave")
	m = await dev.start_match({"mode": "koth", "bots": 0})
	await dev.wait(1.0)
	for v in m.views:
		v.hud.visible = false
	var hp: Vector3 = m.info.hill.pos
	dev.camera_at(0, hp + Vector3(-4, 16, 24), hp + Vector3(0, 3, 0))
	await dev.wait(0.6)
	await dev.shot("koth_zone_far")
	dev.camera_at(0, Vector3(-4, 3, 14), Vector3(0, 0.6, 20))
	await dev.wait(0.6)
	await dev.shot("crayon_close")

## Explosion soot marks on the floor and against a wall.
func sc_scorch(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	await dev.wait(0.8)
	for v in m.views:
		v.hud.visible = false
	Fx.explosion(Vector3(-20, 1.0, -14), 5.0)
	Fx.explosion(Vector3(-6, 1.0, -20), 3.0)
	Fx.explosion(Vector3(-69, 8.0, -30), 5.0)
	await dev.wait(2.5)
	dev.camera_at(0, Vector3(-4, 26, -44), Vector3(-16, 0, -16))
	await dev.wait(0.4)
	await dev.shot("scorch_marks")
	dev.camera_at(0, Vector3(-48, 18, -40), Vector3(-72, 8, -30))
	await dev.wait(0.4)
	await dev.shot("scorch_wall")

# --- performance / memory scenarios (perf agent) ------------------------------------------------------
# Use with tools/shot.ps1, e.g.
#   shot.ps1 -Scenario perf -Extra "--dur=300,--players=1"      long bots match, census every 10 s
#   shot.ps1 -Scenario perfsweep                                  VRAM/RAM cost of each render feature
#   shot.ps1 -Scenario cycle -Extra "--cycles=4"                  menu -> match -> menu ... growth check
#   shot.ps1 -Scenario budget [-Low]                              PASS/FAIL against docs/PERFORMANCE.md budgets


func _locals(n: int) -> Array:
	var locals: Array = []
	for i in n:
		locals.append({"name": "Player %d" % (i + 1), "device": i - 1, "team": i % 2})
	return locals


## Bots match with 1-4 local players; logs a full census every 10 s and a growth summary at the end.
func sc_perf(dev: Node) -> void:
	var dur := float(dev.args.get("dur", "60"))
	var players := int(dev.args.get("players", "1"))
	var m: Match = await dev.start_match({"mode": str(dev.args.get("mode", "tdm")), "bots": int(dev.args.get("n", "10")), "bot_skill": 0.6,
		"locals": _locals(players), "time_limit": dur + 120.0})
	for p in m.local_participants():
		var rc: RemoteController = dev.script_controller(p)
		rc.state.fire = false
		p.trooper.invulnerable_time = 99999.0
	await dev.wait(2.0)
	dev.breakdown("start")
	var t := 0.0
	var first := {}
	var samples: Array = []
	var shot_i := 0
	while t < dur:
		await dev.wait(5.0)
		t += 5.0
		for p in m.local_participants():
			if p.trooper:
				p.trooper.invulnerable_time = 99999.0
		dev.ws_now()
		var s: Dictionary = dev.snapshot()
		s["t"] = t
		samples.append(s)
		if t >= 15.0 and first.is_empty():
			first = s
		dev.log_line("perf t=%.0f %s | fx=%d proj=%d pawns=%d" % [t, dev.fmt_snapshot(s), m.fx_root.get_child_count(), m.proj_root.get_child_count(), m.pawns_root.get_child_count()])
		if int(t) % 60 == 0 or t >= dur:
			dev.log_line("  pipelines: " + str(s.pipe_detail))
			dev.breakdown("t=%.0f" % t)
			await dev.shot("perf_%02d" % shot_i)
			shot_i += 1
	var last: Dictionary = samples[samples.size() - 1]
	var mins := maxf((float(last.t) - float(first.get("t", 0.0))) / 60.0, 0.01)
	var fps_sum := 0.0
	var fps_min := 9999.0
	for s in samples:
		fps_sum += float(s.fps)
		fps_min = minf(fps_min, float(s.fps))
	dev.log_line("PERF SUMMARY players=%d quality=%d renderer=%s dur=%.0fs | peak ws=%.0f mem=%.0f vid=%.0f tex=%.0f buf=%.0f nodes=%d objs=%d draws=%d | fps avg=%.0f min=%.0f" % [
		players, Settings.quality, RenderingServer.get_current_rendering_method(), dur, dev.peaks.ws, dev.peaks.mem, dev.peaks.vid, dev.peaks.tex, dev.peaks.buf,
		dev.peaks.nodes, dev.peaks.objs, dev.peaks.draws, fps_sum / samples.size(), fps_min])
	if not first.is_empty():
		dev.log_line("GROWTH from t=%.0f to t=%.0f: ws %+.1f MB/min, mem %+.2f MB/min, objs %+.0f/min, nodes %+.0f/min, res %+.0f/min, orphans %d -> %d" % [
			first.t, last.t, (last.ws - first.ws) / mins, (last.mem - first.mem) / mins, (last.objs - first.objs) / mins,
			(last.nodes - first.nodes) / mins, (last.res - first.res) / mins, first.orphans, last.orphans])


## Turns render features off one by one and logs what each one costs (VRAM and working set).
func sc_perfsweep(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": int(dev.args.get("n", "0"))})
	dev.camera_at(0, Vector3(66, 70, 52), Vector3(-10, 5, -10))
	await dev.wait(4.0)
	dev.breakdown("sweep")
	var env: Environment = null
	var probe: ReflectionProbe = null
	var sun: DirectionalLight3D = null
	for n in m.world_root.get_children():
		if n is WorldEnvironment:
			env = (n as WorldEnvironment).environment
		elif n is ReflectionProbe:
			probe = n
		elif n is DirectionalLight3D:
			sun = n
	var vp: SubViewport = m.views[0].viewport
	var steps := ["root3d_off", "taa_off", "msaa_off", "sdfgi_off", "volfog_off", "ssil_off", "ssao_off", "glow_off", "probe_freed", "sun_shadow_off", "omni_shadows_off",
		"scale_0.75", "props_freed", "pawns_freed"]
	dev.ws_now()
	var prev: Dictionary = dev.snapshot()
	dev.log_line("sweep baseline %s" % dev.fmt_snapshot(prev))
	for st: String in steps:
		match st:
			"root3d_off": m.get_tree().root.disable_3d = true
			"taa_off": vp.use_taa = false
			"msaa_off": vp.msaa_3d = Viewport.MSAA_DISABLED
			"sdfgi_off": env.sdfgi_enabled = false
			"volfog_off": env.volumetric_fog_enabled = false
			"ssil_off": env.ssil_enabled = false
			"ssao_off": env.ssao_enabled = false
			"glow_off": env.glow_enabled = false
			"probe_freed":
				if probe:
					probe.queue_free()
			"sun_shadow_off":
				if sun:
					sun.shadow_enabled = false
			"omni_shadows_off":
				for n in m.find_children("*", "Light3D", true, false):
					if not (n is DirectionalLight3D):
						(n as Light3D).shadow_enabled = false
			"msaa_taa_off":
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.use_taa = false
			"scale_0.75": vp.scaling_3d_scale = 0.75
			"props_freed":
				var props := m.world_root.get_node_or_null("Props")
				if props:
					m.props_by_id.clear()
					props.queue_free()
			"pawns_freed":
				for p in m.participants:
					p.pawn = null
					p.trooper = null
				m.set_physics_process(false)
				for c in m.pawns_root.get_children():
					c.queue_free()
		await dev.wait(2.5)
		dev.ws_now()
		var s: Dictionary = dev.snapshot()
		dev.log_line("sweep %-16s ws=%+.0f mem=%+.1f vid=%+.0f tex=%+.0f buf=%+.0f draws=%+d fps=%d   (%s)" % [st, s.ws - prev.ws, s.mem - prev.mem, s.vid - prev.vid,
			s.tex - prev.tex, s.buf - prev.buf, s.draws - prev.draws, s.fps, dev.fmt_snapshot(s)])
		prev = s
	await dev.shot("sweep_end")


## Idle measurement: waits and logs (run with -Engine "res://src/dev/empty.tscn" for the engine floor).
func sc_idle(dev: Node) -> void:
	for i in int(dev.args.get("n", "4")):
		await dev.wait(2.0)
		dev.ws_now()
		dev.log_line("idle %s" % dev.fmt_snapshot(dev.snapshot()))
	dev.breakdown("idle")


## Reverse sweep: start on Medium (run with --quality=1) and turn the High features on one by one,
## logging the working-set / VRAM cost of each (driver pipeline memory shows up here, not when turning off).
func sc_featureon(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	dev.camera_at(0, Vector3(66, 70, 52), Vector3(-10, 5, -10))
	await dev.wait(3.0)
	var env: Environment = null
	var sun: DirectionalLight3D = null
	for n in m.world_root.get_children():
		if n is WorldEnvironment:
			env = (n as WorldEnvironment).environment
		elif n is DirectionalLight3D:
			sun = n
	var vp: SubViewport = m.views[0].viewport
	var order: Array = str(dev.args.get("order", "taa+shadow4+ssil+volfog+sdfgi")).split("+")
	dev.ws_now()
	var prev: Dictionary = dev.snapshot()
	dev.log_line("featureon baseline %s" % dev.fmt_snapshot(prev))
	for st: String in order:
		match st:
			"taa": vp.use_taa = true
			"msaa": vp.msaa_3d = Viewport.MSAA_2X
			"shadow4": sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			"ssil":
				env.ssil_enabled = true
				env.ssil_radius = 8.0
				env.ssil_intensity = 0.8
			"volfog":
				env.volumetric_fog_enabled = true
				env.volumetric_fog_density = 0.0025
			"sdfgi":
				env.sdfgi_enabled = true
				env.sdfgi_use_occlusion = true
				env.sdfgi_cascades = int(dev.args.get("cascades", "4"))
				env.sdfgi_min_cell_size = 0.6
			"sdfgi_occl_off": env.sdfgi_use_occlusion = false
		await dev.wait(3.0)
		dev.ws_now()
		var s: Dictionary = dev.snapshot()
		dev.log_line("featureon %-10s ws=%+.0f mem=%+.1f vid=%+.0f tex=%+.0f buf=%+.0f pipelines=%+d fps=%d" % [st, s.ws - prev.ws, s.mem - prev.mem, s.vid - prev.vid,
			s.tex - prev.tex, s.buf - prev.buf, s.pipelines - prev.pipelines, s.fps])
		prev = s
	await dev.shot("featureon_end")


## Menu -> match -> menu ... : memory must come back to the same level after every match.
func sc_cycle(dev: Node) -> void:
	var cycles := int(dev.args.get("cycles", "3"))
	var match_time := float(dev.args.get("match_time", "20"))
	var at_menu: Array = []
	for c in cycles:
		get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
		await dev.wait(4.0)
		dev.ws_now()
		var s: Dictionary = dev.snapshot()
		at_menu.append(s)
		dev.log_line("cycle %d menu  %s | %s" % [c, dev.fmt_snapshot(s), dev.cache_sizes()])
		var m: Match = await dev.start_match({"mode": "tdm", "bots": int(dev.args.get("n", "10")), "bot_skill": 0.6, "locals": _locals(int(dev.args.get("players", "1")))})
		for p in m.local_participants():
			dev.script_controller(p)
		await dev.wait(match_time)
		dev.ws_now()
		dev.log_line("cycle %d match %s | fx=%d pawns=%d" % [c, dev.fmt_snapshot(dev.snapshot()), m.fx_root.get_child_count(), m.pawns_root.get_child_count()])
		Game.go_to_menu()
		await dev.wait(0.5)
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
	await dev.wait(4.0)
	dev.ws_now()
	var last: Dictionary = dev.snapshot()
	at_menu.append(last)
	dev.log_line("cycle end menu  %s" % dev.fmt_snapshot(last))
	if dev.args.has("keys"):
		dev.log_line("meshgen keys: " + ", ".join(PackedStringArray(MeshGen._cache.keys().slice(-40))))
		dev.log_line("mats keys: " + ", ".join(PackedStringArray(Mats._cache.keys().slice(-30))))
	var a: Dictionary = at_menu[1] if at_menu.size() > 2 else at_menu[0]
	dev.log_line("CYCLE GROWTH (menu after match 1 -> menu after match %d): ws %+.0f MB, mem %+.1f MB, vid %+.0f MB, objs %+d, nodes %+d, res %+d, orphans %d" % [
		cycles, last.ws - a.ws, last.mem - a.mem, last.vid - a.vid, last.objs - a.objs, last.nodes - a.nodes, last.res - a.res, last.orphans])
	dev.breakdown("menu end")


## Cost of each material/shader kind (run with -Engine "res://src/dev/empty.tscn"): builds the room
## lighting + environment of the current quality, then shows one new material kind at a time and logs
## the working-set / pipeline growth it causes. --kinds=a+b+c picks the list.
func sc_shadercost(dev: Node) -> void:
	var root := Node3D.new()
	get_tree().root.add_child(root)
	var size := Vector3(144, 92, 112)
	if not dev.args.has("nolight"):
		MapBuilder._lighting(size, root)
		for n in root.get_children():
			if (n is ReflectionProbe and dev.args.has("noprobe")) or (n is DirectionalLight3D and dev.args.has("nosun")) 					or (n is WorldEnvironment and dev.args.has("noenv")) or (n is OmniLight3D and dev.args.has("noomni")):
				n.free()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 6, 14)
	cam.current = true
	get_viewport().use_taa = Settings.quality >= 2
	var floor_mi := MeshGen.rbox(Vector3(40, 1, 40), 0.2, Mats.matte(Color(0.8, 0.8, 0.8)), Vector3(0, -0.5, 0), root)
	floor_mi.name = "Floor"
	await dev.wait(3.0)
	var kinds: Array = str(dev.args.get("kinds", "plastic+matte+metal+emissive+fx+fx_add+textured+textured_obj+toy+toy_sphere+fabric+art+glass+wallpaper")).split("+", false)
	dev.ws_now()
	var prev: Dictionary = dev.snapshot()
	dev.log_line("shadercost baseline %s" % dev.fmt_snapshot(prev))
	var x := -12.0
	var tex := "res://assets/textures/"
	for k: String in kinds:
		var mat: Material = null
		var mesh: Mesh = MeshGen.rounded_box(Vector3(2, 2, 2), 0.3)
		match k:
			"plastic": mat = Mats.plastic(Color(0.9, 0.2, 0.2))
			"matte": mat = Mats.matte(Color(0.2, 0.9, 0.2))
			"metal": mat = Mats.metal(Color(0.8, 0.8, 0.8))
			"emissive": mat = Mats.emissive(Color(1, 0.8, 0.2))
			"fx": mat = Mats.fx(Color(1, 1, 1, 0.5))
			"fx_add": mat = Mats.fx(Color(1, 1, 1, 0.5), true)
			"textured": mat = Mats.textured(tex + "oak_veneer_01/albedo.jpg", tex + "oak_veneer_01/normal.jpg", tex + "oak_veneer_01/rough.jpg", 0.03)
			"textured_obj": mat = Mats.textured(tex + "oak_veneer_01/albedo.jpg", tex + "oak_veneer_01/normal.jpg", tex + "oak_veneer_01/rough.jpg", 0.03, Color.WHITE, 0.8, false)
			"toy": mat = Mats.toy(Color(0.2, 0.4, 0.9))
			"toy_sphere":
				mat = Mats.toy(Color(0.9, 0.4, 0.2))
				var sm := SphereMesh.new()
				mesh = sm
			"fabric": mat = Mats.fabric(Color(0.9, 0.9, 1.0))
			"art": mat = Mats.art()
			"glass": mat = Mats.glass()
			"wallpaper":
				var wp := ShaderMaterial.new()
				wp.shader = load("res://src/map/wallpaper.gdshader")
				mat = wp
			"particles":
				Particles.smoke(Vector3(x, 2, 0), 1.0)
		if mat:
			var mi := MeshGen.inst(mesh, mat, Vector3(x, 1.2, 0), root)
			mi.name = k
		x += 2.5
		await dev.wait(2.5)
		dev.ws_now()
		var s: Dictionary = dev.snapshot()
		dev.log_line("shadercost %-13s ws=%+.0f mem=%+.1f vid=%+.0f pipelines=%+d draws=%d fps=%d" % [k, s.ws - prev.ws, s.mem - prev.mem, s.vid - prev.vid, s.pipelines - prev.pipelines, s.draws, s.fps])
		prev = s
	await dev.shot("shadercost")


## Shader/pipeline churn finder: plays each kind of gameplay event twice (with time for the effects
## to die in between) and logs the pipeline compilations each one triggers. In steady state the
## second round must add ~0 (a growing count means a shader is freed and rebuilt every time).
func sc_churn(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	var me := m.local_participants()[0]
	dev.script_controller(me)
	me.trooper.invulnerable_time = 99999.0
	dev.camera_at(0, Vector3(20, 18, 30), Vector3(0, 2, 0))
	await dev.wait(2.0)
	var events := ["tracer", "muzzle", "impact", "burst", "explosion", "shatter", "trooper_respawn", "toy_wreck", "sfx"]
	for round in 2:
		for ev: String in events:
			var before: Dictionary = dev.snapshot()
			match ev:
				"tracer":
					for i in 10:
						Fx.tracer(Vector3(0, 2, 0), Vector3(10, 2, i))
				"muzzle":
					for i in 10:
						Fx.muzzle(Vector3(0, 2, i), Vector3.FORWARD, 1.0)
				"impact":
					for i in 10:
						Fx.impact(Vector3(i, 0.1, 0), Vector3.UP, i % 2 == 0)
				"burst":
					Fx.burst(Vector3(0, 2, 0), Color(1, 0.5, 0.2), 1.0)
				"explosion":
					Fx.explosion(Vector3(4, 1, 4), 5.0)
				"shatter":
					for pp in m.props_by_id.values():
						if is_instance_valid(pp) and not (pp as PhysicsProp).broken:
							(pp as PhysicsProp).shatter()
							break
				"trooper_respawn":
					var bot_p: Participant = null
					for p in m.participants:
						if p != me:
							bot_p = p
					if bot_p == null:
						# no bots: kill and respawn the local trooper
						me.trooper.invulnerable_time = 0.0
						me.trooper.take_damage(9999.0, -1)
						await dev.wait(3.5)
						if me.trooper:
							me.trooper.invulnerable_time = 99999.0
				"toy_wreck":
					var toys := m.get_tree().get_nodes_in_group("toys")
					for t in toys:
						if (t as Pawn).alive:
							(t as Pawn).take_damage(99999.0, -1)
							break
				"sfx":
					Sfx.play_at("explosion", Vector3.ZERO)
			await dev.wait(3.0)
			var after: Dictionary = dev.snapshot()
			dev.log_line("churn r%d %-16s pipelines %+d  (%s)  objs %+d res %+d mem %+.1f" % [round, ev, after.pipelines - before.pipelines, after.pipe_detail,
				after.objs - before.objs, after.res - before.res, after.mem - before.mem])
		await dev.wait(8.0)


## Memory budget check (PASS/FAIL per metric, exit code 4 on FAIL). See src/dev/mem_budget.gd.
func sc_budget(dev: Node) -> void:
	var players := int(dev.args.get("players", "1"))
	var dur := float(dev.args.get("dur", "40"))
	var m: Match = await dev.start_match({"mode": "tdm", "bots": int(dev.args.get("n", "10")), "bot_skill": 0.6, "locals": _locals(players), "time_limit": dur + 120.0})
	for p in m.local_participants():
		dev.script_controller(p)
		p.trooper.invulnerable_time = 99999.0
	var t := 0.0
	var pipes_mid := 0
	while t < dur:
		await dev.wait(5.0)
		t += 5.0
		dev.ws_now()
		dev._track_peaks(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
		if t <= dur - 15.0:
			pipes_mid = int(dev.snapshot().pipelines)
	var bd: Dictionary = dev.breakdown("budget")
	var s: Dictionary = dev.snapshot()
	# texture content checks: biggest dimension and uncompressed (non-VRAM-compressed) texture memory
	var max_dim := 0
	var raw_mb := 0.0
	for t2: Texture2D in dev.last_textures:
		if t2.resource_path.begins_with("res://"):
			max_dim = maxi(max_dim, maxi(t2.get_width(), t2.get_height()))
			if t2.get_format() in [Image.FORMAT_RGBA8, Image.FORMAT_RGB8, Image.FORMAT_RGBAH, Image.FORMAT_RGBAF, Image.FORMAT_LA8, Image.FORMAT_RG8]:
				raw_mb += dev.texture_bytes(t2) / 1048576.0
	var measured := {
		"ws": dev.peaks.ws, "mem": dev.peaks.mem, "vid": dev.peaks.vid, "tex_res": bd.tex_mb, "nodes": dev.peaks.nodes,
		"objs": dev.peaks.objs, "draws": dev.peaks.draws, "shaders": bd.shaders, "max_tex_dim": max_dim,
		"uncompressed_tex_mb": raw_mb, "pipelines_late": int(s.pipelines) - pipes_mid, "orphans": s.orphans,
	}
	var profile := MemBudget.profile_name(players)
	if not MemBudget.check(dev, profile, measured):
		dev.exit_code = 4


# --- UI scenarios (UI agent) -----------------------------------------------------------------------------
# Every menu screen and settings tab, driven only by simulated keyboard / gamepad events (no mouse).
#   shot.ps1 -Scenario ui_menus [-Resolution 1920x1080] [-Extra "--lang=fr"]
#   shot.ps1 -Scenario ui_match       pause, settings, controls, scoreboard, results in a real match
#   shot.ps1 -Scenario ui_split       2-player split-screen: per-player pause and scoreboard
#   shot.ps1 -Scenario ui_persist     settings save/load round trip + display plan checks (no window changes)

## Press + release a key (physical + logical keycode, so both gameplay and UI actions see it).
func _ui_key(dev: Node, k: Key, hold := 0.05) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await dev.wait(hold)
	var r := e.duplicate() as InputEventKey
	r.pressed = false
	Input.parse_input_event(r)
	await dev.wait(0.12)


## Press + release a gamepad button on a device.
func _ui_pad(dev: Node, b: JoyButton, device := 0, hold := 0.05) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = b
	e.pressed = true
	Input.parse_input_event(e)
	await dev.wait(hold)
	var r := InputEventJoypadButton.new()
	r.device = device
	r.button_index = b
	r.pressed = false
	Input.parse_input_event(r)
	await dev.wait(0.12)


func _ui_focus(dev: Node) -> void:
	var f := get_viewport().gui_get_focus_owner()
	dev.log_line("focus: %s" % (str(f.get_path()).get_file() + " (" + f.get_class() + ")" if f else "none"))


func _ui_reset(dev: Node) -> void:
	Settings.reset_all()
	Settings.language = str(dev.args.get("lang", "en"))
	Settings.apply_live("")
	Settings.last_input_pad = true


func _ui_menu() -> MainMenu:
	return get_tree().current_scene as MainMenu


func sc_ui_menus(dev: Node) -> void:
	_ui_reset(dev)
	Settings.title_seen = false
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
	await dev.wait(3.5)
	await dev.shot("ui_01_title")
	await _ui_pad(dev, JOY_BUTTON_A)
	await dev.wait(0.8)
	await dev.shot("ui_02_home")
	_ui_focus(dev)
	# Custom Match (2nd button) with the d-pad
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN)
	await _ui_pad(dev, JOY_BUTTON_A)
	await dev.wait(0.7)
	_ui_focus(dev)
	await dev.shot("ui_03_setup")
	await _ui_pad(dev, JOY_BUTTON_DPAD_RIGHT)
	await _ui_pad(dev, JOY_BUTTON_DPAD_RIGHT)
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN)
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN)
	await _ui_pad(dev, JOY_BUTTON_DPAD_RIGHT)
	await dev.wait(0.4)
	_ui_focus(dev)
	await dev.shot("ui_04_setup_ctf")
	await _ui_pad(dev, JOY_BUTTON_B)
	await dev.wait(0.5)
	# Local multiplayer: pad 0 opened it (auto-joined), pad 1 joins, changes team, both ready, continue
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN)
	await _ui_pad(dev, JOY_BUTTON_A)
	await dev.wait(0.6)
	await _ui_pad(dev, JOY_BUTTON_A, 1)
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN, 1)
	await _ui_pad(dev, JOY_BUTTON_DPAD_LEFT, 1)
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN, 0)
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN, 0)
	await _ui_pad(dev, JOY_BUTTON_DPAD_RIGHT, 0)
	await _ui_pad(dev, JOY_BUTTON_A, 0)
	await dev.wait(0.5)
	await dev.shot("ui_05_lobby")
	var lobby := _ui_menu().top() as LocalLobby
	dev.log_line("lobby slots: %s" % [lobby.slots if lobby else "none"])
	await _ui_pad(dev, JOY_BUTTON_A, 1)
	await dev.wait(0.3)
	await dev.shot("ui_05b_lobby_ready")
	await _ui_pad(dev, JOY_BUTTON_A, 0)
	await dev.wait(0.7)
	dev.log_line("after all ready: top=%s" % _ui_menu().top().get_script().get_global_name())
	await dev.shot("ui_06_local_setup")
	await _ui_pad(dev, JOY_BUTTON_B)
	await dev.wait(0.4)
	await _ui_key(dev, KEY_ESCAPE)   # the keyboard isn't in the lobby: Esc leaves it
	await dev.wait(0.5)
	Settings.last_input_pad = true
	# Online: a fake LAN server answers the browser
	var fake := LanDiscovery.new()
	add_child(fake)
	var fake_ok := fake.start_server(func() -> Dictionary: return {"name": "Bedroom Battle", "mode": "ctf", "port": 24680, "map": "Kid's Bedroom", "players": 3, "max": 8, "id": "fake", "version": 1})
	dev.log_line("fake LAN server: %s" % fake_ok)
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN)
	await _ui_pad(dev, JOY_BUTTON_A)
	await dev.wait(3.5)
	_ui_focus(dev)
	await dev.shot("ui_07_online")
	# join a closed port: connection card, then the error
	var om := _ui_menu().top() as OnlineMenu
	if om:
		om.call("_join", "127.0.0.1:24611")
		await dev.wait(0.4)
		await dev.shot("ui_08_connecting")
		var t := 0.0
		while t < 14.0 and om.get("_connecting"):
			await dev.wait(0.5)
			t += 0.5
		await dev.wait(0.3)
		await dev.shot("ui_09_connect_error")
		await _ui_pad(dev, JOY_BUTTON_A)
	fake.stop()
	fake.queue_free()
	# host setup (focus is back on the address field)
	await _ui_pad(dev, JOY_BUTTON_DPAD_UP)
	_ui_focus(dev)
	await _ui_pad(dev, JOY_BUTTON_A)
	await dev.wait(0.6)
	await dev.shot("ui_10_host_setup")
	await _ui_pad(dev, JOY_BUTTON_B)
	await dev.wait(0.3)
	await _ui_pad(dev, JOY_BUTTON_B)
	await dev.wait(0.5)
	# Settings, every tab with RB
	_ui_menu()._open_settings()
	await dev.wait(0.8)
	var tabs := ["display", "graphics", "audio", "controls", "gameplay", "accessibility", "language"]
	for i in tabs.size():
		if i > 0:
			await _ui_pad(dev, JOY_BUTTON_RIGHT_SHOULDER)
			await dev.wait(0.5)
		if tabs[i] == "graphics":
			await dev.wait(1.5)   # GPU list
		_ui_focus(dev)
		await dev.shot("ui_s%d_%s" % [i + 1, tabs[i]])
	# rebinding: Controls tab, first binding row (Move forward) -> capture -> press K
	var sm := _ui_menu().top() as SettingsMenu
	for k in 3:
		await _ui_pad(dev, JOY_BUTTON_LEFT_SHOULDER)
	await dev.wait(0.4)
	for k in 8:
		await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN)
	_ui_focus(dev)
	await _ui_pad(dev, JOY_BUTTON_A)
	await dev.wait(0.5)
	await dev.shot("ui_s8_capture")
	await _ui_key(dev, KEY_K)
	await dev.wait(0.3)
	dev.log_line("move_forward kb after rebind: %s" % [Settings.binding_list("move_forward", false)])
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN)
	await _ui_pad(dev, JOY_BUTTON_A)
	await dev.wait(0.4)
	await _ui_key(dev, KEY_W)
	dev.log_line("after binding W to Move back: fwd=%s back=%s" % [Settings.binding_list("move_forward", false), Settings.binding_list("move_back", false)])
	await dev.shot("ui_s9_rebound")
	# display apply -> keep dialog
	for k in 3:
		await _ui_pad(dev, JOY_BUTTON_LEFT_SHOULDER)
	await dev.wait(0.4)
	await _ui_pad(dev, JOY_BUTTON_DPAD_RIGHT)
	await dev.wait(0.2)
	if sm:
		sm.call("_on_apply")
	await dev.wait(1.2)
	await dev.shot("ui_s10_keep_display")
	dev.log_line("window plan: %s" % Settings.window_plan())
	await dev.wait(14.5)
	dev.log_line("window_mode after timeout: %d (expected 0 = reverted)" % Settings.window_mode)
	# leave with unsaved changes
	await _ui_pad(dev, JOY_BUTTON_RIGHT_SHOULDER)
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN)
	await _ui_pad(dev, JOY_BUTTON_DPAD_RIGHT)
	await _ui_pad(dev, JOY_BUTTON_B)
	await dev.wait(0.6)
	await dev.shot("ui_s11_unsaved")
	await _ui_pad(dev, JOY_BUTTON_DPAD_RIGHT)
	await _ui_pad(dev, JOY_BUTTON_A)
	await dev.wait(0.6)
	_ui_focus(dev)
	# credits + quit confirmation
	_ui_menu()._open_credits()
	await dev.wait(2.5)
	await dev.shot("ui_12_credits")
	await _ui_pad(dev, JOY_BUTTON_B)
	await dev.wait(0.5)
	await _ui_pad(dev, JOY_BUTTON_B)
	await dev.wait(0.5)
	await dev.shot("ui_13_quit_confirm")
	await _ui_pad(dev, JOY_BUTTON_B)
	await dev.wait(0.3)
	# loading screen
	LoadingScreen.open({"mode": "koth", "map": "bedroom"})
	await dev.wait(0.6)
	await dev.shot("ui_14_loading")
	dev.log_line("ui_menus done")


func sc_ui_match(dev: Node) -> void:
	_ui_reset(dev)
	Settings.last_input_pad = false
	var m: Match = await dev.start_match({"mode": str(dev.args.get("mode", "ctf")), "bots": 7, "bot_skill": 0.5, "score_limit": 3,
		"locals": [{"name": "Player", "device": HumanController.DEVICE_ANY, "team": 0}]})
	m.config["stay_after_end"] = true
	await dev.wait(4.0)
	dev.log_line("window %s  view %s  subviewport %s" % [get_window().size, m.views[0].size, m.views[0].viewport.size])
	await dev.shot("ui_m1_hud")
	# possess prompt with the right glyph: put the trooper next to the tank
	var p := m.local_participants()[0]
	var tank := _toy(m, "tank")
	if tank and p.trooper:
		_teleport(p.trooper, tank.global_position + tank.global_basis.x * 3.5)
		await dev.wait(0.6)
		await dev.shot("ui_m2_prompt_kb")
		Settings.last_input_pad = true
		Settings.input_device_changed.emit(true)
		await dev.wait(0.3)
		await dev.shot("ui_m3_prompt_pad")
	# scoreboard (hold Tab)
	var e := InputEventKey.new()
	e.keycode = KEY_TAB
	e.physical_keycode = KEY_TAB
	e.pressed = true
	Input.parse_input_event(e)
	await dev.wait(0.5)
	await dev.shot("ui_m4_scoreboard")
	var r := e.duplicate() as InputEventKey
	r.pressed = false
	Input.parse_input_event(r)
	await dev.wait(0.3)
	# pause (Esc), then settings, controls, leave confirmation
	await _ui_key(dev, KEY_ESCAPE)
	await dev.wait(0.6)
	dev.log_line("paused=%s" % get_tree().paused)
	_ui_focus(dev)
	await dev.shot("ui_m5_pause")
	await _ui_key(dev, KEY_DOWN)
	await _ui_key(dev, KEY_ENTER)
	await dev.wait(0.8)
	await _ui_key(dev, KEY_E)
	await dev.wait(0.6)
	await dev.shot("ui_m6_pause_settings")
	await _ui_key(dev, KEY_ESCAPE)
	await dev.wait(0.5)
	await _ui_key(dev, KEY_DOWN)
	await _ui_key(dev, KEY_ENTER)
	await dev.wait(0.6)
	await dev.shot("ui_m7_controls")
	await _ui_key(dev, KEY_ESCAPE)
	await dev.wait(0.4)
	await _ui_key(dev, KEY_DOWN)
	await _ui_key(dev, KEY_ENTER)
	await dev.wait(0.5)
	await dev.shot("ui_m8_leave_confirm")
	await _ui_key(dev, KEY_ESCAPE)
	await dev.wait(0.3)
	await _ui_key(dev, KEY_ESCAPE)
	await dev.wait(0.4)
	dev.log_line("paused after resume=%s" % get_tree().paused)
	# results
	for q in m.participants:
		q.stats["takeovers"] = randi() % 4
		q.stats["wrecks"] = randi() % 3
	m.mode.team_scores[0] = 3
	m.end_match()
	await dev.wait(2.5)
	await dev.shot("ui_m9_results")
	dev.log_line("ui_match done")


func sc_ui_split(dev: Node) -> void:
	_ui_reset(dev)
	var locals: Array = [{"name": "Captain Crayon", "device": -1, "team": 0}, {"name": "Major Mayhem", "device": 0, "team": 1}]
	if int(dev.args.get("players", "2")) >= 3:
		locals.append({"name": "Nova", "device": 1, "team": 0})
		locals.append({"name": "Bolt", "device": 2, "team": 1})
	var m: Match = await dev.start_match({"mode": str(dev.args.get("mode", "koth")), "bots": 4, "locals": locals})
	await dev.wait(4.0)
	await dev.shot("ui_p1_split_hud")
	# P2 (pad 0) holds Back: only their scoreboard
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = JOY_BUTTON_BACK
	e.pressed = true
	Input.parse_input_event(e)
	await dev.wait(0.5)
	await dev.shot("ui_p2_split_scoreboard")
	var r := InputEventJoypadButton.new()
	r.device = 0
	r.button_index = JOY_BUTTON_BACK
	r.pressed = false
	Input.parse_input_event(r)
	# P2 pauses with Start; the keyboard must not drive their menu
	await _ui_pad(dev, JOY_BUTTON_START, 0)
	await dev.wait(0.6)
	await _ui_key(dev, KEY_DOWN)
	_ui_focus(dev)
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN, 0)
	_ui_focus(dev)
	await dev.shot("ui_p3_split_pause_p2")
	await _ui_pad(dev, JOY_BUTTON_START, 0)
	await dev.wait(0.4)
	dev.log_line("paused after P2 resume=%s" % get_tree().paused)
	dev.log_line("ui_split done")


func sc_ui_persist(dev: Node) -> void:
	var path := "user://settings_roundtrip_test.cfg"
	Settings.reset_all()
	var before := Settings.save_path
	Settings.save_path = path
	Settings.fov = 88.0
	Settings.gamma = 1.2
	Settings.window_mode = 3
	Settings.resolution = Vector2i(1600, 900)
	Settings.language = "fr"
	Settings.crosshair_style = 3
	Settings.apply_preset(3)
	var b: Dictionary = Settings.bindings.duplicate(true)
	b["jump"]["kb"] = ["k:%d" % KEY_J]
	Settings.bindings = b
	Settings.recent_servers = ["192.168.1.20", "10.0.0.5:24690"]
	Settings.save_settings()
	var saved := Settings.snapshot()
	Settings.reset_all()
	Settings.load_path = path
	Settings.load_settings()
	var bad: Array[String] = []
	var now := Settings.snapshot()
	for k in saved:
		if str(saved[k]) != str(now[k]):
			bad.append("%s: %s != %s" % [k, saved[k], now[k]])
	dev.log_line("ROUNDTRIP %s %s" % ["PASS" if bad.is_empty() else "FAIL", ", ".join(bad)])
	dev.log_line("preset after load: %d (3 = Ultra)  detect=%d" % [Settings.gfx_preset, Settings.detect_preset()])
	for wm in 4:
		Settings.window_mode = wm
		dev.log_line("window_mode %d -> plan %s" % [wm, Settings.window_plan()])
	dev.log_line("launch args (gpu 1, d3d12): %s" % [_launch_preview()])
	dev.log_line("restart pending now: %s" % SettingsMenu.restart_pending())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Settings.save_path = before
	Settings.load_path = Settings.PATH
	Settings.reset_all()
	Settings.language = "en"
	Settings.apply_live("")


func _launch_preview() -> PackedStringArray:
	var g := Settings.gpu_index
	var d := Settings.rendering_driver
	Settings.gpu_index = 1
	Settings.rendering_driver = "d3d12"
	var a := Settings.launch_args()
	Settings.gpu_index = g
	Settings.rendering_driver = d
	return a


func sc_ui_dbg(dev: Node) -> void:
	_ui_reset(dev)
	Settings.title_seen = false
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
	await dev.wait(2.0)
	get_viewport().gui_focus_changed.connect(func(c: Control) -> void: dev.log_line("focus changed -> %s" % c.name))
	await _ui_pad(dev, JOY_BUTTON_A)
	for i in 6:
		_ui_focus(dev)
		await dev.wait(0.15)
	_ui_focus(dev)
	var mm := _ui_menu()
	dev.log_line("layer size %s  menu size %s  top=%s top size %s" % [mm._layer.size, mm.size, mm.top().name, mm.top().size])
	await _ui_pad(dev, JOY_BUTTON_DPAD_DOWN)
	_ui_focus(dev)
	dev.log_line("last_input_pad=%s" % Settings.last_input_pad)
	await _ui_key(dev, KEY_DOWN)
	_ui_focus(dev)
	dev.log_line("last_input_pad=%s" % Settings.last_input_pad)
	var l := LocalLobby.new()
	dev.log_line("'menu' in lobby: %s" % ("menu" in l))
	l.free()
	await _ui_pad(dev, JOY_BUTTON_DPAD_UP)
	_ui_focus(dev)
	var f := get_viewport().gui_get_focus_owner() as Button
	f.pressed.connect(func() -> void: dev.log_line("PRESSED fired"))
	f.button_down.connect(func() -> void: dev.log_line("button_down fired"))
	await _ui_pad(dev, JOY_BUTTON_A)
	await dev.wait(0.5)
	dev.log_line("top after A: %s" % mm.top().name)
	await _ui_key(dev, KEY_ENTER)
	await dev.wait(0.5)
	dev.log_line("top after Enter: %s" % mm.top().name)
