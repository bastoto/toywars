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
	# out of the way (other rooms of the house give a spectator spot); cameras scale with the room
	var spot: Variant = m.map_data.get("spectator")
	_teleport(me.trooper, MapBuilder.v3(spot) if spot is Array else Vector3(0, 0.5, -54))
	Engine.time_scale = float(dev.args.get("speed", "1"))
	var possessions := {}
	var t := 0.0
	var shot_i := 0
	var rs: Vector3 = m.info.get("size", Vector3(144, 92, 112))
	var k := Vector3(rs.x / 144.0, 1.0, rs.z / 112.0)
	var cams := [
		[Vector3(66, 70, 52) * k, Vector3(-10, 5, -10) * k],
		[Vector3(-66, 60, -50) * k, Vector3(20, 0, 20) * k],
		[Vector3(0, 85, 0.1), Vector3(0, 0, 0)],
	]
	while t < dur:
		await dev.wait(1.0)
		t += 1.0 * Engine.time_scale
		if not is_instance_valid(m) or m.is_over():
			dev.log_line("t=%.0f match over" % t)
			break
		if is_instance_valid(me.trooper):
			me.trooper.invulnerable_time = 9999.0
		for p in m.participants:
			if p.is_bot and p.pawn and p.pawn.is_toy:
				possessions[p.pawn.kind] = possessions.get(p.pawn.kind, 0) + 1
		if m.mode is ModeCTF:
			# flag runs: where the carrier is and how they're doing (bot CTF tuning)
			for f in (m.mode as ModeCTF).flags:
				var cp: Participant = f.carrier
				if f.state == "carried" and cp and is_instance_valid(cp.pawn):
					var own: Dictionary = (m.mode as ModeCTF).flags[1 - int(f.team)]
					dev.log_line("ctf t=%.0f %s carries: %.0f from home, hp %.0f%%, own flag %s" % [t, cp.name, cp.pawn.global_position.distance_to(own.home), cp.pawn.health_ratio() * 100.0, own.state])
		if int(t) % 10 == 0 or t >= dur:
			var c: Array = cams[shot_i % cams.size()]
			dev.camera_at(0, c[0], c[1])
			await dev.wait(0.2)
			await dev.shot("bots_%02d" % shot_i)
			dev.log_line("t=%.0f fps=%d  %s | %s" % [t, Engine.get_frames_per_second(), m.mode.hud_text(me), m.mode.status_text(me)])
			shot_i += 1
	Engine.time_scale = 1.0
	if not is_instance_valid(m):
		return
	var lines: Array[String] = []
	for p in m.participants:
		lines.append("%s team=%d k=%d d=%d pawn=%s" % [p.name, p.team, p.kills, p.deaths, p.pawn.kind if is_instance_valid(p.pawn) else "-"])
	dev.log_line("\n".join(lines))
	dev.log_line("score: %s  possession-seconds: %s" % [m.mode.hud_text(me), possessions])
	# follow a bot in third person for a final gameplay-like shot
	for p in m.participants:
		if p.is_bot and is_instance_valid(p.pawn) and not m.is_over():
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
	# input -> motion and prediction corrections: start / stop / turn a few times (Net logs each start)
	for k in 6:
		rc.set_aim(rc.aim_yaw + 1.3, -0.05)
		rc.state.move = Vector2(0.0 if k % 3 == 2 else (1.0 if k % 2 == 0 else -1.0), 1.0).normalized()
		await dev.wait(0.9)
		rc.state.move = Vector2.ZERO
		await dev.wait(0.7)
	var ms: Array[float] = []
	if Net.lab:
		ms.assign(Net.lab.get("motion_samples"))
	var avg := 0.0
	for v in ms:
		avg += v
	avg = avg / maxf(1.0, float(ms.size()))
	var ps: Dictionary = Pawn.pred_stats
	dev.log_line("NET FEEL: prediction %s, lag %s, input -> motion avg %.0f ms over %d starts (max %.0f); corrections %d of %d snapshots, avg %.2f, max %.2f units" % [
		"on" if Net.predict else "off", str(dev.args.get("net_lag", "0")), avg, ms.size(), ms.max() if not ms.is_empty() else 0.0,
		int(ps.n), int(ps.snaps), float(ps.sum) / maxf(1.0, float(ps.n)), float(ps.max)])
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
	var kills := 0
	for q in m.participants:
		kills += q.deaths
	dev.log_line("NET CORPSES: deaths on the scoreboard %d, deaths seen here %d, corpses %d, wreck pieces %d" % [kills, Pawn.deaths_seen, Corpse.spawned, Debris.pieces])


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


# ======================================================================================

# Animation scenarios (anim branch). Frames are captured on a tracking camera and composed into
# contact sheets (shots/<scenario>/<name>.png) so a whole cycle can be judged in one image.
# =============================================================================================

## An open "studio" room: empty floor, one bookshelf + book stacks, a row of sleeping toys.
func _studio_map() -> Dictionary:
	return {
		"name": "Anim Studio",
		"room": {"size": [144, 92, 112], "wallpaper": ["#9ecbee", "#b3dbf5"], "floor": "laminate"},
		"props": [
			{"type": "bookshelf", "pos": [65, 0, -30], "rot": -90},
			{"type": "book_stack", "pos": [40, 0, -40], "rot": 10, "params": {"count": 5}},
			{"type": "book", "pos": [44, 0.0, -28], "rot": 35},
		],
		"toys": [
			{"type": "tank", "pos": [-40, 0.2, 34], "rot": 0},
			{"type": "racer", "pos": [-22, 0.2, 34], "rot": 0},
			{"type": "plane", "pos": [-4, 0.2, 36], "rot": 0},
			{"type": "doll", "pos": [14, 0.2, 34], "rot": 0},
			{"type": "teddy", "pos": [28, 0.2, 34], "rot": 0},
			{"type": "robot", "pos": [42, 0.2, 34], "rot": 0},
		],
		"spawns": [{"team": 0, "pos": [-50, 0, -10], "rot": 0}, {"team": 1, "pos": [50, 0, 50], "rot": 0}],
		"flags": [{"team": 0, "pos": [-60, 0, -45]}, {"team": 1, "pos": [60, 0, 45]}],
		"hill": {"pos": [0, 0.0, -40], "radius": 8.0},
	}


func _studio(dev: Node) -> Match:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": _studio_map(), "time_limit": 900.0})
	for v in m.views:
		v.hud.visible = false
	return m


## Camera at `pawn` + offset (world space if `world`, else in the pawn's frame), looking at its centre.
func _cam_on(dev: Node, pawn: Node3D, off: Vector3, look_h: float, world := true) -> void:
	var xf := (pawn as Node3D).get_global_transform_interpolated() if pawn is Node3D else Transform3D()
	var o := xf.origin
	var from := o + (off if world else xf.basis * off)
	dev.camera_at(0, from, o + Vector3.UP * look_h)


## Capture `frames` images every `interval` seconds (game time) while the camera tracks the pawn.
## Wait in game time (follows Engine.time_scale, unlike dev.wait).
func _gw(t: float) -> void:
	await get_tree().create_timer(t, true, false, false).timeout


func _film(dev: Node, pawn: Node3D, off: Vector3, look_h: float, frames: int, interval: float, sheet: String, cols := 4, world := true, crop := 0.5) -> void:
	var imgs: Array[Image] = []
	var t := 0.0
	var next := 0.0
	while imgs.size() < frames:
		if not is_instance_valid(pawn):
			break
		_cam_on(dev, pawn, off, look_h, world)
		await get_tree().process_frame
		t += get_process_delta_time()
		if t >= next:
			next += interval
			await RenderingServer.frame_post_draw
			imgs.append(_grab(crop))
	_save_sheet(dev, imgs, cols, sheet)


## Screen capture, cropped around the centre (crop 0.5 = middle half: a 2x zoom at full detail).
func _grab(crop := 0.5) -> Image:
	var img := get_viewport().get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	var cw := int(w * crop)
	var ch := int(h * crop)
	return img.get_region(Rect2i((w - cw) / 2, (h - ch) / 2, cw, ch))


func _save_sheet(dev: Node, imgs: Array[Image], cols: int, sheet: String) -> void:
	if imgs.is_empty():
		return
	var w := imgs[0].get_width()
	var h := imgs[0].get_height()
	var rows := ceili(float(imgs.size()) / cols)
	var out := Image.create(w * mini(cols, imgs.size()), h * rows, false, imgs[0].get_format())
	for i in imgs.size():
		out.blit_rect(imgs[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	var path: String = dev.shots_dir.path_join(sheet + ".png")
	out.save_png(path)
	dev.log_line("sheet " + path)


## Trooper: idle, walk, run, sprint, strafe, backpedal, crouch, jump, fire, throw, reload, hit, death.
func sc_anim_trooper(dev: Node) -> void:
	var m := await _studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	var tr := p.trooper as Trooper
	tr.invulnerable_time = 9999.0
	var start := Vector3(-55, 0.05, 0)
	var east := -PI * 0.5   # facing +X
	_teleport(tr, start)
	rc.set_aim(east, 0.0)
	await _gw(1.2)
	var side := Vector3(0, 0.9, 4.2)       # camera on the trooper's right (+Z when facing +X)
	await _film(dev, tr, Vector3(2.6, 1.4, 2.4), 1.0, 4, 0.6, "idle")
	Engine.time_scale = 0.25
	for g in [["walk", 0.3, false, 0.07], ["run", 1.0, false, 0.05], ["sprint", 1.0, true, 0.05]]:
		_teleport(tr, start)
		rc.set_aim(east, 0.0)
		rc.state.move = Vector2(0, g[1])
		rc.state.sprint = g[2]
		await _gw(0.35)
		dev.log_line("%s speed %.2f  phase %.2f" % [g[0], Vector2(tr.velocity.x, tr.velocity.z).length(), tr._biped.phase])
		await _film(dev, tr, side, 0.9, 8, g[3], "gait_" + g[0])
		rc.state.move = Vector2.ZERO
		rc.state.sprint = false
	# run seen from the front and from behind (feet must not cross)
	_teleport(tr, start)
	rc.state.move = Vector2(0, 1)
	await _gw(0.3)
	await _film(dev, tr, Vector3(4.5, 1.0, 0.0), 0.9, 4, 0.06, "run_front", 4)
	_teleport(tr, start)
	await _gw(0.3)
	await _film(dev, tr, Vector3(-4.5, 1.3, 0.6), 0.9, 4, 0.06, "run_back", 4)
	rc.state.move = Vector2.ZERO
	# strafe + backpedal (camera in front-ish)
	_teleport(tr, start)
	rc.state.move = Vector2(1, 0)
	await _gw(0.3)
	await _film(dev, tr, Vector3(4.0, 1.2, 1.5), 0.9, 4, 0.06, "strafe")
	_teleport(tr, start + Vector3(10, 0, 0))
	rc.state.move = Vector2(0, -1)
	await _gw(0.3)
	await _film(dev, tr, Vector3(1.8, 1.0, 4.0), 0.9, 4, 0.06, "backpedal")
	rc.state.move = Vector2.ZERO
	# crouch walk
	_teleport(tr, start)
	rc.state.crouch = true
	rc.state.move = Vector2(0, 0.6)
	await _gw(0.4)
	await _film(dev, tr, side, 0.7, 4, 0.07, "crouch_walk")
	rc.state.move = Vector2.ZERO
	await _gw(0.3)
	await _film(dev, tr, Vector3(2.2, 1.2, 2.6), 0.7, 1, 0.1, "crouch_idle", 1)
	rc.state.crouch = false
	# jump (standing): takeoff, rise, apex, fall, land, recover
	_teleport(tr, start)
	await _gw(0.4)
	rc.state.jump = true
	await _gw(0.05)
	rc.state.jump = false
	await _film(dev, tr, side + Vector3(0, -0.3, 0), 0.9, 8, 0.11, "jump")
	# running jump
	_teleport(tr, start)
	rc.state.move = Vector2(0, 1)
	await _gw(0.3)
	rc.state.jump = true
	await _gw(0.05)
	rc.state.jump = false
	await _film(dev, tr, side + Vector3(0, -0.3, 0), 0.9, 8, 0.1, "jump_run")
	rc.state.move = Vector2.ZERO
	Engine.time_scale = 1.0
	await _gw(0.5)
	# aim pitch: up / level / down
	_teleport(tr, start)
	var imgs: Array[Image] = []
	for pitch in [0.7, 0.0, -0.6]:
		rc.set_aim(east, pitch)
		rc.state.fire = true
		await _gw(0.3)
		rc.state.fire = false
		_cam_on(dev, tr, Vector3(1.0, 1.3, 3.4), 1.2)
		await _gw(0.05)
		await RenderingServer.frame_post_draw
		imgs.append(_grab(0.5))
	_save_sheet(dev, imgs, 3, "aim_pitch")
	rc.set_aim(east, 0.0)
	# firing burst (recoil) in slow motion
	Engine.time_scale = 0.25
	rc.state.fire = true
	await _film(dev, tr, Vector3(1.2, 1.4, 2.8), 1.2, 4, 0.03, "fire")
	rc.state.fire = false
	await _gw(0.3)
	# grenade throw
	tr.grenade_cd = 0.0
	rc.state.alt_fire = true
	await _gw(0.05)
	rc.state.alt_fire = false
	await _film(dev, tr, Vector3(1.6, 1.4, 3.2), 1.2, 8, 0.07, "throw")
	# reload
	tr.ammo = 3
	rc.state.reload = true
	await _gw(0.05)
	await _film(dev, tr, Vector3(1.4, 1.4, 2.6), 1.2, 8, 0.19, "reload")
	Engine.time_scale = 1.0
	# turn in place: feet step to follow
	_teleport(tr, start)
	await _gw(0.5)
	rc.set_aim(east + 1.2, 0.0)
	Engine.time_scale = 0.35
	await _film(dev, tr, Vector3(0.1, 4.0, 2.0), 0.3, 4, 0.12, "turn_in_place")
	Engine.time_scale = 1.0
	rc.set_aim(east, 0.0)
	# hit reactions + death topple
	await _gw(0.5)
	tr.invulnerable_time = 0.0
	Engine.time_scale = 0.4
	tr.take_damage(25.0, -1, tr.global_position + Vector3(2, 1.2, 0), Vector3(-6, 0, 0))
	await _film(dev, tr, Vector3(0.5, 1.4, 3.6), 1.0, 4, 0.06, "hit")
	tr.take_damage(500.0, -1, tr.global_position + Vector3(2, 1.2, 0), Vector3(-6, 0, 0))
	await _film(dev, tr, Vector3(0.2, 1.2, 4.6), 0.6, 8, 0.12, "death")
	Engine.time_scale = 1.0


## Grab one centred frame (crop) into `imgs`.
func _snap(imgs: Array[Image], crop := 1.0) -> void:
	await RenderingServer.frame_post_draw
	var img := _grab(crop)
	if crop >= 0.99:
		img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	imgs.append(img)


## First-person: viewmodel at rest, walking bob, sprint, firing, reload, throw; camera feel.
func sc_anim_fps(dev: Node) -> void:
	var m := await _studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	var tr := p.trooper as Trooper
	tr.invulnerable_time = 9999.0
	_teleport(tr, Vector3(-55, 0.05, 0))
	rc.set_aim(-PI * 0.5, -0.05)
	p.camera_fps = true
	m.views[0].hud.visible = true
	await _gw(1.0)
	var imgs: Array[Image] = []
	await _snap(imgs)
	rc.state.move = Vector2(0, 1)
	for k in 3:
		await _gw(0.11)
		await _snap(imgs)
	rc.state.sprint = true
	await _gw(0.5)
	await _snap(imgs)
	await _gw(0.12)
	await _snap(imgs)
	rc.state.sprint = false
	rc.state.move = Vector2.ZERO
	await _gw(0.4)
	rc.state.fire = true
	await _gw(0.25)
	await _snap(imgs)
	rc.state.fire = false
	tr.ammo = 2
	rc.state.reload = true
	await _gw(0.5)
	await _snap(imgs)
	await _gw(1.4)
	tr.grenade_cd = 0.0
	rc.state.alt_fire = true
	await _gw(0.1)
	rc.state.alt_fire = false
	await _snap(imgs)
	await _gw(0.08)
	await _snap(imgs)
	await _gw(0.6)
	# fast look turn: sway
	rc.set_aim(-PI * 0.5 + 0.6, 0.1)
	await _gw(0.05)
	await _snap(imgs)
	_save_sheet(dev, imgs, 3, "fps")


## Possess a toy in the studio (teleports the trooper next to it). Returns the toy.
func _possess(dev: Node, m: Match, p: Participant, rc: RemoteController, kind: String) -> Pawn:
	var toy := _toy(m, kind)
	_teleport(p.trooper, toy.global_position + toy.global_basis.x * 3.5)
	await _gw(0.3)
	rc.state.possess = true
	await _gw(0.4)
	dev.log_line("possessed %s -> pawn %s" % [kind, p.pawn.kind if p.pawn else "none"])
	return toy


## Tank: asleep face, wake-up, driving (belts, squat), pivot turn, cannon recoil, suspension on a book.
func sc_anim_tank(dev: Node) -> void:
	var m := await _studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	var tank := _toy(m, "tank")
	await _gw(0.8)
	await _film(dev, tank, Vector3(3.0, 3.5, -9.0), 1.6, 2, 0.6, "tank_asleep", 2)
	tank = await _possess(dev, m, p, rc, "tank")
	await _film(dev, tank, Vector3(3.0, 3.5, -9.0), 1.6, 4, 0.12, "tank_wake", 4)
	_teleport(tank, Vector3(-40, 0.3, 0))
	tank.rotation.y = -PI * 0.5
	rc.set_aim(-PI * 0.5, 0.0)
	await _gw(0.5)
	Engine.time_scale = 0.3
	rc.state.move = Vector2(0, 1)
	await _film(dev, tank, Vector3(0.0, 3.0, 11.0), 1.2, 8, 0.12, "tank_drive", 4)
	rc.state.move = Vector2(0, 0)
	await _film(dev, tank, Vector3(0.0, 3.0, 11.0), 1.2, 4, 0.12, "tank_brake", 4)
	# pivot turn in place (belts run opposite ways)
	rc.state.move = Vector2(-1, 0)
	await _gw(0.3)
	await _film(dev, tank, Vector3(5.0, 9.0, 8.0), 1.0, 4, 0.15, "tank_pivot", 4)
	rc.state.move = Vector2.ZERO
	await _gw(0.6)
	# fire: barrel recoil + hull rock
	rc.set_aim(tank.rotation.y, 0.05)
	await _gw(0.8)
	rc.state.fire = true
	await _gw(0.06)
	rc.state.fire = false
	await _film(dev, tank, Vector3(9.0, 3.0, 3.0), 1.5, 8, 0.05, "tank_fire", 4)
	Engine.time_scale = 1.0
	# turret looking sideways + eyes following
	rc.set_aim(tank.rotation.y + 1.2, 0.3)
	await _gw(1.2)
	await _film(dev, tank, Vector3(-4.0, 3.5, -9.0) .rotated(Vector3.UP, tank.rotation.y + PI * 0.5), 1.6, 1, 0.1, "tank_look", 1)
	# drive over the book (suspension)
	var book := _prop_near(m, Vector3(44, 0, -28), 10.0)
	if book:
		_teleport(tank, book.global_position + Vector3(-14, 0.3, 0))
		tank.rotation.y = -PI * 0.5
		rc.set_aim(-PI * 0.5, 0.0)
		await _gw(0.4)
		Engine.time_scale = 0.3
		rc.state.move = Vector2(0, 0.7)
		await _gw(0.6)
		await _film(dev, tank, Vector3(0.0, 2.5, 10.0), 1.0, 8, 0.15, "tank_bump", 4)
		rc.state.move = Vector2.ZERO
		Engine.time_scale = 1.0


## Racer (suspension, steering, roll, hop) and plane (prop disc, gear, banking, control surfaces).
func sc_anim_vehicles(dev: Node) -> void:
	var m := await _studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	var racer := _toy(m, "racer")
	await _gw(0.6)
	await _film(dev, racer, Vector3(3.5, 3.0, -8.5), 1.8, 1, 0.1, "racer_asleep", 1)
	racer = await _possess(dev, m, p, rc, "racer")
	_teleport(racer, Vector3(-50, 0.3, -20))
	racer.rotation.y = -PI * 0.5
	rc.set_aim(-PI * 0.5, -0.1)
	await _gw(0.4)
	Engine.time_scale = 0.3
	rc.state.move = Vector2(0, 1)
	await _gw(0.4)
	await _film(dev, racer, Vector3(0.0, 2.5, 10.0), 1.5, 4, 0.1, "racer_accel", 4)
	rc.state.move = Vector2(0.9, 1)
	await _film(dev, racer, Vector3(-6.0, 3.5, 8.0), 1.5, 4, 0.12, "racer_turn", 4)
	rc.state.move = Vector2(0, 1)
	rc.state.alt_fire = true
	await _gw(0.06)
	rc.state.alt_fire = false
	await _film(dev, racer, Vector3(0.0, 2.0, 11.0), 2.0, 8, 0.1, "racer_hop", 4)
	rc.state.move = Vector2(0, -1)
	await _film(dev, racer, Vector3(0.0, 2.5, 10.0), 1.5, 4, 0.1, "racer_brake", 4)
	rc.state.move = Vector2.ZERO
	Engine.time_scale = 1.0
	await _gw(0.6)
	await _film(dev, racer, Vector3(-3.0, 3.2, -8.0) .rotated(Vector3.UP, racer.rotation.y), 2.0, 1, 0.1, "racer_awake", 1)
	rc.state.possess = true
	await _gw(0.6)
	# plane
	var plane := _toy(m, "plane")
	await _film(dev, plane, Vector3(4.0, 3.5, -10.0), 1.5, 1, 0.1, "plane_asleep", 1)
	plane = await _possess(dev, m, p, rc, "plane")
	rc.set_aim(plane.rotation.y, 0.35)
	rc.state.move = Vector2(0, 1)
	await _film(dev, plane, Vector3(6.0, 2.0, 9.0), 1.5, 4, 0.25, "plane_takeoff", 4)
	rc.set_aim(plane.rotation.y + 1.4, 0.1)
	await _film(dev, plane, Vector3(0.0, 4.0, 14.0), 1.5, 4, 0.2, "plane_bank", 4, false)
	rc.set_aim(plane.rotation.y, 0.6)
	await _film(dev, plane, Vector3(9.0, 1.0, 4.0), 1.5, 2, 0.2, "plane_climb", 2, false)
	rc.state.move = Vector2.ZERO


## Walking toys: asleep, wake, walk / run, attack, jump, from the side.
func sc_anim_walkers(dev: Node) -> void:
	var m := await _studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	var only := str(dev.args.get("kind", ""))
	for kind in ["doll", "teddy", "robot"]:
		if only != "" and kind != only:
			continue
		var toy := _toy(m, kind)
		if toy == null:
			continue
		await _gw(0.3)
		var h := toy.tps_pivot.y * 0.5
		await _film(dev, toy, Vector3(4.0, h + 1.0, -9.0), h, 1, 0.1, kind + "_asleep", 1)
		toy = await _possess(dev, m, p, rc, kind)
		var spot := Vector3(-50, 0.2, 20 - 16 * ["doll", "teddy", "robot"].find(kind))
		_teleport(toy, spot)
		rc.set_aim(-PI * 0.5, 0.0)
		await _gw(0.8)
		await _film(dev, toy, Vector3(-4.0, h + 1.0, -9.0).rotated(Vector3.UP, -PI * 0.5), h, 1, 0.1, kind + "_awake", 1)
		Engine.time_scale = 0.3
		for g in [["walk", 0.4, false], ["run", 1.0, false], ["sprint", 1.0, true]]:
			_teleport(toy, spot)
			rc.state.move = Vector2(0, g[1])
			rc.state.sprint = g[2]
			await _gw(0.5)
			var spd: float = Vector2(toy.velocity.x, toy.velocity.z).length()
			dev.log_line("%s %s speed %.1f" % [kind, g[0], spd])
			var cycle := 0.6 if kind != "robot" else 0.4
			await _film(dev, toy, Vector3(0, h, h * 2.6 + 4.0), h, 8, cycle / 8.0, "%s_%s" % [kind, g[0]], 4)
			if g[0] == "walk":
				_teleport(toy, spot)
				await _gw(0.4)
				await _film(dev, toy, Vector3(h * 2.4 + 4.0, h * 0.8, h * 0.6), h, 4, cycle / 4.0, "%s_walk_front" % kind, 4)
		rc.state.move = Vector2.ZERO
		rc.state.sprint = false
		await _gw(0.4)
		# attack (fire) and alt, seen from the front three-quarters
		rc.state.fire = true
		await _film(dev, toy, Vector3(h * 2.2 + 3.0, h, h * 1.2), h, 4, 0.12, kind + "_fire", 4)
		rc.state.fire = false
		await _gw(0.5)
		rc.state.alt_fire = true
		await _gw(0.06)
		var y0 := toy.global_position.y
		await _film(dev, toy, Vector3(h * 2.2 + 4.0, h, h * 1.4), h, 4, 0.14, kind + "_alt", 4)
		dev.log_line("%s alt: rose %.2f, vy %.1f, floor %s" % [kind, toy.global_position.y - y0, toy.velocity.y, toy.grounded()])
		rc.state.alt_fire = false
		await _gw(1.0)
		rc.state.special = true
		await _gw(0.06)
		await _film(dev, toy, Vector3(h * 1.4, h, h * 2.2 + 4.0), h, 4, 0.12, kind + "_special", 4)
		await _gw(0.8)
		# jump (+ double jump for the doll)
		rc.state.jump = true
		await _gw(0.1)
		rc.state.jump = false
		await _gw(0.25)
		rc.state.jump = true
		await _gw(0.06)
		rc.state.jump = false
		await _film(dev, toy, Vector3(0, h, h * 2.6 + 4.0), h, 8, 0.08, kind + "_jump", 4)
		Engine.time_scale = 1.0
		await _gw(0.8)
		rc.state.possess = true
		await _gw(0.6)


## Books: a blast on the shelf (books fly, covers flap, pages flutter), a tossed book tumbling
## open, and how they settle on the floor.
func sc_anim_books(dev: Node) -> void:
	var m := await _studio(dev)
	var p := m.local_participants()[0]
	p.trooper.invulnerable_time = 9999.0
	_teleport(p.trooper, Vector3(-60, 0.1, 40))
	await _gw(1.0)
	var books: Array = []
	for v in m.props_by_id.values():
		if v is BookProp:
			books.append(v)
	dev.log_line("books: %d" % books.size())
	# 1) tossed floor book, slow motion, fixed camera watching the arc
	var book: BookProp = _prop_near(m, Vector3(44, 0, -28), 10.0) as BookProp
	if book:
		dev.camera_at(0, book.global_position + Vector3(-26, 12, 18), book.global_position + Vector3(-8, 6, 0))
		await _gw(0.2)
		book.sleeping = false
		book.linear_velocity = Vector3(-9.0, 18.0, 2.0)
		book.angular_velocity = Vector3(2.0, 1.0, 9.0)
		Engine.time_scale = 0.3
		var imgs: Array[Image] = []
		for k in 12:
			await _gw(0.11)
			await _snap(imgs, 0.8)
		_save_sheet(dev, imgs, 4, "book_toss")
		Engine.time_scale = 1.0
		await _gw(2.0)
		await _film(dev, book, Vector3(-8.0, 10.0, 9.0), 0.0, 1, 0.1, "book_toss_rest", 1, true, 0.6)
		dev.log_line("toss: active=%s angles=%s" % [book._active, str(book._ang)])
	# 2) books knocked off the shelf (as a shell blast would), watched from the side
	var shelf_books: Array = []
	for b in books:
		var bp := b as BookProp
		if bp.global_position.x > 58.0 and bp.global_position.y > 15.0 and bp.global_position.y < 30.0 and absf(bp.global_position.z + 30.0) < 12.0:
			shelf_books.append(bp)
	dev.log_line("knocking %d shelf books" % shelf_books.size())
	dev.camera_at(0, Vector3(30, 22, 4), Vector3(56, 8, -28))
	await _gw(0.3)
	Engine.time_scale = 0.3
	for b in shelf_books:
		var bp := b as BookProp
		bp.sleeping = false
		bp.linear_velocity = Vector3(randf_range(-22, -12), randf_range(4, 12), randf_range(-6, 6))
		bp.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-4, 4), randf_range(-8, 8))
	var imgs2: Array[Image] = []
	for k in 8:
		await _gw(0.12)
		await _snap(imgs2, 0.8)
	_save_sheet(dev, imgs2, 4, "book_shelf_fall")
	Engine.time_scale = 1.0
	await _gw(3.0)
	imgs2.clear()
	dev.camera_at(0, Vector3(30, 20, -10), Vector3(48, 0, -30))
	await _gw(0.3)
	await _snap(imgs2, 0.8)
	dev.camera_at(0, Vector3(40, 9, -50), Vector3(50, 0, -30))
	await _gw(0.3)
	await _snap(imgs2, 0.8)
	_save_sheet(dev, imgs2, 2, "book_shelf_after")
	var shown := 0
	var open := 0
	for b in books:
		if is_instance_valid(b) and (b as BookProp)._shown:
			shown += 1
			var bp := b as BookProp
			if bp._ang.size() > 1 and (absf(bp._ang[0]) > 0.5 or absf(bp._ang[1]) > 0.5):
				open += 1
	dev.log_line("after: rigs shown %d, lying open %d" % [shown, open])


## Online client: joins a local dedicated server and films remote pawns (bots) to check that their
## animation is derived correctly from replicated state. Run: tools/nettest.ps1 -Scenario netanim
func sc_netanim(dev: Node) -> void:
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
	for v in m.views:
		v.hud.visible = false
	await dev.wait(5.0)
	var filmed := 0
	var seen := {}
	for round in 6:
		for n in m.pawns_root.get_children():
			if not is_instance_valid(n):
				continue # freed while we were filming the previous one
			var pw := n as Pawn
			if pw == null or not pw.alive or not pw.visible or seen.has(pw.kind):
				continue
			if pw.participant and pw.participant.id == Net.my_pid:
				continue
			if Vector2(pw.velocity.x, pw.velocity.z).length() < 2.0:
				continue
			seen[pw.kind] = true
			var h := pw.tps_pivot.y * 0.5
			dev.log_line("filming remote %s speed %.1f lod %d" % [pw.kind, pw.velocity.length(), pw.anim_lod])
			await _film(dev, pw, Vector3(h * 1.5 + 2.5, h + 1.0, h * 1.5 + 2.5), h, 8, 0.07, "remote_" + pw.kind, 4)
			filmed += 1
			if filmed >= 4:
				break
		if filmed >= 4:
			break
		await dev.wait(2.0)
	dev.log_line("filmed %d remote pawns" % filmed)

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
		"gfx_deskplane": [Vector3(31, 38, -31), Vector3(38, 28.5, -40)],
		"gfx_racer": [Vector3(16, 6, 28), Vector3(10, 1.5, 36)],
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


# =============================================================================================
# Toy roster scenarios (toys branch): new walking fighters (knight, dino, monkey, ninja, pirate).
# =============================================================================================

const ROSTER := ["knight", "dino", "monkey", "ninja", "pirate"]


## Open studio with a row of the new fighters (+ a teddy and a doll as sparring partners).
func _roster_map() -> Dictionary:
	var toys: Array = []
	var x := -30.0
	for k in ROSTER:
		if ResourceLoader.exists("res://src/pawns/toys/%s.gd" % k):
			toys.append({"type": k, "pos": [x, 0.2, 30], "rot": 0})
			x += 13.0
	toys.append({"type": "teddy", "pos": [40, 0.2, 10], "rot": 90})
	toys.append({"type": "doll", "pos": [40, 0.2, -10], "rot": 90})
	return {
		"name": "Roster Studio",
		"room": {"size": [144, 92, 112], "wallpaper": ["#f7c9a8", "#fad8c0"], "floor": "laminate"},
		"props": [
			{"type": "block", "pos": [-20, 0, -20], "rot": 15, "params": {"size": 6.0, "color": 0}},
			{"type": "block", "pos": [-12, 0, -22], "rot": -10, "params": {"size": 5.0, "color": 2}},
			{"type": "book", "pos": [-16, 0.3, -12], "rot": 35},
			{"type": "book_stack", "pos": [20, 0, -30], "rot": 10, "params": {"count": 4}},
			{"type": "ball", "pos": [0, 0, -34], "rot": 0, "params": {"radius": 5.0}},
		],
		"toys": toys,
		"spawns": [{"team": 0, "pos": [-50, 0, -10], "rot": 0}, {"team": 1, "pos": [50, 0, 50], "rot": 0}],
		"flags": [{"team": 0, "pos": [-60, 0, -45]}, {"team": 1, "pos": [60, 0, 45]}],
		"hill": {"pos": [0, 0.0, -40], "radius": 8.0},
	}


func _roster_studio(dev: Node) -> Match:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": _roster_map(), "time_limit": 900.0})
	for v in m.views:
		v.hud.visible = false
	return m


## Close-up portraits of every new fighter: asleep (3/4 front), then awake from the front.
func sc_roster(dev: Node) -> void:
	var m := await _roster_studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	_teleport(p.trooper, Vector3(-55, 0.05, -40))
	await _gw(1.0)
	dev.camera_at(0, Vector3(-4, 8.5, 4), Vector3(-4, 3.4, 30))
	await _gw(0.4)
	await dev.shot("roster_lineup")
	for kind in ROSTER:
		var toy := _toy(m, kind)
		if toy == null:
			continue
		var h := toy.tps_pivot.y * 0.5
		await _film(dev, toy, Vector3(4.5, h + 1.5, -8.5), h, 1, 0.1, "%s_asleep" % kind, 1, true, 0.62)
		await _film(dev, toy, Vector3(-1.5, h + 0.6, -5.5), h + 1.5, 1, 0.1, "%s_face" % kind, 1, true, 0.62)
		toy = await _possess(dev, m, p, rc, kind)
		rc.set_aim(0.0, 0.0)
		await _gw(1.4)
		await _film(dev, toy, Vector3(-4.5, h + 1.2, -8.0), h, 1, 0.1, "%s_awake" % kind, 1, true, 0.62)
		await _film(dev, toy, Vector3(6.0, h + 0.8, 5.0), h, 1, 0.1, "%s_back" % kind, 1, true, 0.62)
		rc.state.possess = true
		await _gw(0.6)
		_teleport(p.trooper, Vector3(-55, 0.05, -40))
		await _gw(0.3)


## Knight: walk/run cycle, the 3-hit combo, raising the shield and blocking shots, hit + stagger.
func sc_anim_knight(dev: Node) -> void:
	var m := await _roster_studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	var kn := await _possess(dev, m, p, rc, "knight")
	kn.invulnerable_time = 0.0
	var east := -PI * 0.5
	_teleport(kn, Vector3(-50, 0.1, 0))
	rc.set_aim(east, 0.0)
	await _gw(1.0)
	var side := Vector3(0, 2.6, 11.0)
	Engine.time_scale = 0.3
	for g in [["walk", 0.55, false], ["run", 1.0, true]]:
		_teleport(kn, Vector3(-50, 0.1, 0))
		rc.state.move = Vector2(0, g[1])
		rc.state.sprint = g[2]
		await _gw(0.4)
		dev.log_line("knight %s speed %.2f" % [g[0], Vector2(kn.velocity.x, kn.velocity.z).length()])
		await _film(dev, kn, side, 3.0, 8, 0.06, "knight_" + g[0])
		rc.state.move = Vector2.ZERO
		rc.state.sprint = false
	await _gw(0.5)
	# combo against the air, slow motion, camera front-right
	_teleport(kn, Vector3(-40, 0.1, 0))
	rc.set_aim(east, 0.0)
	await _gw(0.6)
	rc.state.fire = true
	await _film(dev, kn, Vector3(7.0, 3.5, 7.5), 3.2, 16, 0.04, "knight_combo", 4)
	rc.state.fire = false
	await _gw(0.6)
	# block: raise the shield; get shot by the teddy-side
	rc.state.alt_fire = true
	await _gw(0.5)
	await _film(dev, kn, Vector3(6.0, 3.5, -7.0), 3.2, 1, 0.1, "knight_block", 1)
	Engine.time_scale = 1.0
	var hp0 := kn.health
	for i in 6:
		kn.take_damage(20.0, -1, kn.global_position + Vector3(4, 3, 0), Vector3(-6, 0, 0))
		await _gw(0.15)
	dev.log_line("knight blocked 6x20 frontal: lost %.0f hp, hud '%s'" % [hp0 - kn.health, kn.call("ammo_text")])
	Engine.time_scale = 0.3
	kn.take_damage(20.0, -1, kn.global_position + Vector3(4, 3, 0), Vector3(-6, 0, 0))
	await _film(dev, kn, Vector3(6.0, 3.5, -7.0), 3.2, 4, 0.05, "knight_blockhit", 4)
	rc.state.alt_fire = false
	Engine.time_scale = 1.0
	await _gw(0.5)
	hp0 = kn.health
	kn.take_damage(20.0, -1, kn.global_position + Vector3(-4, 3, 0), Vector3(6, 0, 0))
	dev.log_line("knight unblocked 20 from behind: lost %.0f hp" % (hp0 - kn.health))
	Engine.time_scale = 0.3
	await _film(dev, kn, Vector3(6.0, 3.5, -7.0), 3.2, 4, 0.06, "knight_hit", 4)
	Engine.time_scale = 1.0
	# swing at the teddy: knockback + damage
	var ted := _toy(m, "teddy")
	_teleport(kn, ted.global_position + Vector3(-4.2, 0.1, 0))
	rc.set_aim(east, 0.0)
	await _gw(0.5)
	var t_hp := ted.health
	rc.state.fire = true
	await _gw(1.4)
	rc.state.fire = false
	dev.log_line("teddy took %.0f from a combo, moved %.1f" % [t_hp - ted.health, ted.global_position.distance_to(Vector3(40, 0.2, 10))])
	await _film(dev, kn, Vector3(3.0, 5.0, 10.0), 3.0, 1, 0.1, "knight_vs_teddy", 1)


## Possess `kind` in the roster studio, park it at `at` facing east. Returns the toy.
func _roster_take(dev: Node, m: Match, p: Participant, rc: RemoteController, kind: String, at: Vector3) -> Pawn:
	var toy := await _possess(dev, m, p, rc, kind)
	toy.invulnerable_time = 0.0
	_teleport(toy, at)
	rc.set_aim(-PI * 0.5, 0.0)
	await _gw(0.8)
	return toy


## A gait sheet: walk (half stick) and run (sprint), side camera, slow motion.
func _roster_gaits(dev: Node, rc: RemoteController, toy: Pawn, start: Vector3, cam: Vector3, look_h: float) -> void:
	Engine.time_scale = 0.3
	for g in [["walk", 0.55, false], ["run", 1.0, true]]:
		_teleport(toy, start)
		await _gw(0.05)
		_teleport(toy, start)
		rc.state.move = Vector2(0, g[1])
		rc.state.sprint = g[2]
		await _gw(0.5)
		dev.log_line("%s %s speed %.2f" % [toy.kind, g[0], Vector2(toy.velocity.x, toy.velocity.z).length()])
		await _film(dev, toy, cam, look_h, 8, 0.06, "%s_%s" % [toy.kind, g[0]])
		rc.state.move = Vector2.ZERO
		rc.state.sprint = false
	Engine.time_scale = 1.0
	await _gw(0.4)


## Dino: stompy walk, bite, roar shoving a teddy and a blocking knight.
func sc_anim_dino(dev: Node) -> void:
	var m := await _roster_studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	var dn := await _roster_take(dev, m, p, rc, "dino", Vector3(-50, 0.1, 0))
	await _roster_gaits(dev, rc, dn, Vector3(-50, 0.1, 0), Vector3(0, 3.0, 13.0), 2.8)
	_teleport(dn, Vector3(-40, 0.1, 0))
	rc.set_aim(-PI * 0.5, 0.0)
	await _gw(0.6)
	Engine.time_scale = 0.3
	rc.state.fire = true
	await _gw(0.02)
	rc.state.fire = false
	await _film(dev, dn, Vector3(8.0, 4.0, 9.0), 3.0, 12, 0.05, "dino_bite", 4)
	await _gw(0.3)
	rc.state.alt_fire = true
	await _gw(0.02)
	rc.state.alt_fire = false
	await _film(dev, dn, Vector3(9.0, 4.0, 9.0), 3.0, 12, 0.11, "dino_roar", 4)
	Engine.time_scale = 1.0
	# roar at the teddy and a (sleeping) knight
	var ted := _toy(m, "teddy")
	var kn := _toy(m, "knight")
	var t0 := ted.global_position
	_teleport(dn, ted.global_position + Vector3(-7.0, 0.1, 0))
	if kn:
		_teleport(kn, ted.global_position + Vector3(-1.0, 0.1, 5.0))
	rc.set_aim(-PI * 0.5, 0.0)
	await _gw(0.8)
	var hp := ted.health
	dn.set("_roar_cd", 0.0)
	rc.state.alt_fire = true
	await _gw(0.02)
	rc.state.alt_fire = false
	await _gw(0.55)
	await _film(dev, dn, Vector3(4.0, 7.0, 14.0), 2.0, 4, 0.12, "dino_roar_hit", 4)
	dev.log_line("roar: teddy lost %.0f hp, pushed %.1f; dino hud '%s'" % [hp - ted.health, ted.global_position.distance_to(t0), dn.call("ammo_text")])
	await _gw(1.0)
	hp = ted.health
	rc.state.fire = true
	await _gw(1.3)
	rc.state.fire = false
	dev.log_line("bites: teddy lost %.0f hp" % (hp - ted.health))


## Cymbal monkey: waddle, clash sequence, dash into a teddy.
func sc_anim_monkey(dev: Node) -> void:
	var m := await _roster_studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	var mk := await _roster_take(dev, m, p, rc, "monkey", Vector3(-50, 0.1, 0))
	await _roster_gaits(dev, rc, mk, Vector3(-50, 0.1, 0), Vector3(0, 2.4, 10.0), 2.2)
	_teleport(mk, Vector3(-40, 0.1, 0))
	rc.set_aim(-PI * 0.5, 0.0)
	await _gw(0.6)
	Engine.time_scale = 0.3
	rc.state.fire = true
	await _gw(0.02)
	rc.state.fire = false
	await _film(dev, mk, Vector3(6.5, 3.0, -6.5), 2.6, 12, 0.045, "monkey_clap", 4)
	Engine.time_scale = 1.0
	await _gw(0.4)
	var ted := _toy(m, "teddy")
	var t0 := ted.global_position
	_teleport(mk, ted.global_position + Vector3(-5.0, 0.1, 0))
	rc.set_aim(-PI * 0.5, 0.0)
	await _gw(0.6)
	var hp := ted.health
	rc.state.fire = true
	await _gw(0.02)
	rc.state.fire = false
	await _gw(0.35)
	await _film(dev, mk, Vector3(3.0, 6.0, 11.0), 2.0, 1, 0.1, "monkey_clap_hit", 1)
	dev.log_line("clap: teddy lost %.0f hp, pushed %.1f" % [hp - ted.health, ted.global_position.distance_to(t0)])
	# dash
	_teleport(mk, Vector3(-40, 0.1, -20))
	rc.set_aim(-PI * 0.5, 0.0)
	await _gw(0.5)
	Engine.time_scale = 0.3
	rc.state.move = Vector2(0, 1)
	rc.state.alt_fire = true
	await _gw(0.02)
	rc.state.alt_fire = false
	await _film(dev, mk, Vector3(0.0, 3.0, 11.0), 2.2, 8, 0.05, "monkey_dash", 4)
	rc.state.move = Vector2.ZERO
	Engine.time_scale = 1.0


## Ninja: run, star throws, dash, double-jump flip, stars hitting a teddy.
func sc_anim_ninja(dev: Node) -> void:
	var m := await _roster_studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	var nj := await _roster_take(dev, m, p, rc, "ninja", Vector3(-50, 0.1, 0))
	await _roster_gaits(dev, rc, nj, Vector3(-50, 0.1, 0), Vector3(0, 3.0, 11.0), 2.8)
	_teleport(nj, Vector3(-40, 0.1, 0))
	rc.set_aim(-PI * 0.5, 0.0)
	await _gw(0.6)
	Engine.time_scale = 0.25
	rc.state.fire = true
	await _film(dev, nj, Vector3(6.0, 3.5, -7.0), 3.4, 12, 0.04, "ninja_throw", 4)
	rc.state.fire = false
	Engine.time_scale = 1.0
	dev.log_line("ninja hud after throwing: '%s'" % nj.call("ammo_text"))
	await _gw(0.6)
	# dash sideways, then double jump with a flip
	Engine.time_scale = 0.3
	rc.state.move = Vector2(1, 0)
	rc.state.alt_fire = true
	await _gw(0.02)
	rc.state.alt_fire = false
	await _film(dev, nj, Vector3(-2.0, 3.0, 11.0), 3.0, 4, 0.06, "ninja_dash", 4)
	rc.state.move = Vector2.ZERO
	await _gw(0.3)
	rc.state.jump = true
	await _gw(0.05)
	rc.state.jump = false
	await _gw(0.25)
	rc.state.jump = true
	await _gw(0.05)
	rc.state.jump = false
	await _film(dev, nj, Vector3(0.0, 2.0, 13.0), 4.5, 8, 0.06, "ninja_flip", 4)
	Engine.time_scale = 1.0
	await _gw(1.0)
	# stars into the teddy from range
	var ted := _toy(m, "teddy")
	_teleport(nj, ted.global_position + Vector3(-16.0, 0.1, 0))
	rc.set_aim(-PI * 0.5, -0.12)
	await _gw(0.8)
	var hp := ted.health
	rc.state.fire = true
	await _gw(0.3)
	await _film(dev, nj, Vector3(-3.0, 5.0, 9.0), 3.0, 1, 0.1, "ninja_stars_fly", 1)
	await _gw(2.0)
	rc.state.fire = false
	await _gw(0.4)
	dev.log_line("stars: teddy lost %.0f hp in ~2.3 s; hud '%s'" % [hp - ted.health, nj.call("ammo_text")])


## Animation cost in a full bot match: microseconds of posing per rendered frame (all pawns),
## with the camera overview (most pawns MID/FAR) and following a bot (some NEAR).
func sc_anim_perf(dev: Node) -> void:
	var dur := float(dev.args.get("dur", "30"))
	var m: Match = await dev.start_match({"mode": str(dev.args.get("mode", "tdm")), "bots": int(dev.args.get("n", "12")), "bot_skill": 0.6})
	var me := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(me)
	me.trooper.invulnerable_time = 9999.0
	_teleport(me.trooper, Vector3(0, 0.5, -54))
	await _gw(3.0)
	var t := 0.0
	var worst := 0.0
	var sum := 0.0
	var n := 0
	while t < dur:
		if int(t) % 10 == 5:
			for p in m.participants:
				if p.is_bot and p.pawn:
					m.views[0].rig.participant = p
					dev.camera_release(0)
					break
		elif int(t) % 10 == 0:
			dev.camera_at(0, Vector3(66, 70, 52), Vector3(-10, 5, -10))
		Pawn.pose_usec = 0
		Pawn.pose_calls = 0
		var f0 := Engine.get_process_frames()
		await _gw(1.0)
		var frames := maxi(Engine.get_process_frames() - f0, 1)
		var per_frame := float(Pawn.pose_usec) / frames / 1000.0
		worst = maxf(worst, per_frame)
		sum += per_frame
		n += 1
		t += 1.0
		if int(t) % 5 == 0:
			var lods := [0, 0, 0, 0]
			for c in m.pawns_root.get_children():
				var pw := c as Pawn
				if pw and pw.visible:
					lods[clampi(pw.anim_lod, 0, 3)] += 1
			dev.log_line("t=%2.0f anim %.3f ms/frame (%d pose calls/frame) fps=%d pawns=%d lod near/mid/far/hidden=%s" % [t, per_frame, Pawn.pose_calls / frames, Engine.get_frames_per_second(), m.pawns_root.get_child_count(), str(lods)])
	dev.log_line("ANIM COST: mean %.3f ms/frame, worst %.3f ms/frame" % [sum / maxf(n, 1), worst])


## Bedroom placement check: candidate spots for the new fighters, marked from above.
func sc_roster_spots(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	for v in m.views:
		v.hud.visible = false
	await dev.wait(1.0)
	var spots: Array = str(dev.args.get("spots", "")).split("/", false)
	var i := 0
	for s in spots:
		var c: PackedStringArray = (s as String).split(":")
		var pos := Vector3(float(c[0]), float(c[1]) if c.size() > 2 else 0.0, float(c[c.size() - 1]))
		var mk := MeshGen.cylinder(1.6, 0.4, Mats.emissive(Color.from_hsv(float(i) / maxf(spots.size(), 1), 0.9, 1.0), 2.0), pos + Vector3.UP * 0.3, m.fx_root, -1.0, 16)
		mk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lb := Label3D.new()
		lb.text = str(i)
		lb.font_size = 160
		lb.pixel_size = 0.03
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.outline_size = 30
		m.fx_root.add_child(lb)
		lb.global_position = pos + Vector3.UP * 4.0
		i += 1
	# free-space check: a fat capsule at each spot against furniture, props and pawns
	var space := m.get_world_3d().direct_space_state
	i = 0
	for s in spots:
		var c: PackedStringArray = (s as String).split(":")
		var pos := Vector3(float(c[0]), float(c[1]) if c.size() > 2 else 0.0, float(c[c.size() - 1]))
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 8.0, pos + Vector3.DOWN * 4.0, Layers.SOLID))
		var floor_y: float = (down.position as Vector3).y if not down.is_empty() else -99.0
		var q := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 2.0
		cap.height = 6.5
		q.shape = cap
		q.transform = Transform3D(Basis.IDENTITY, Vector3(pos.x, floor_y + 3.4, pos.z))
		q.collision_mask = Layers.SOLID | Layers.PAWNS
		var names: Array[String] = []
		for r in space.intersect_shape(q, 8):
			var o: Object = r.collider
			names.append((o as Node).name if o is Node else str(o))
		var near := ""
		for t in m.get_tree().get_nodes_in_group("toys"):
			var d := (t as Node3D).global_position.distance_to(Vector3(pos.x, floor_y, pos.z))
			if d < 10.0:
				near += " %s@%.0f" % [(t as Pawn).kind, d]
		dev.log_line("spot %d %s floor=%.1f hits=%s near:%s" % [i, str(pos), floor_y, str(names), near])
		i += 1
	dev.camera_at(0, Vector3(0, 88, 1.0), Vector3(0, 0, 0))
	await dev.wait(0.5)
	await dev.shot("spots_top")
	dev.camera_at(0, Vector3(40, 70, 70), Vector3(-5, 0, 0))
	await dev.wait(0.4)
	await dev.shot("spots_se")
	dev.camera_at(0, Vector3(-50, 70, -60), Vector3(5, 0, 5))
	await dev.wait(0.4)
	await dev.shot("spots_nw")


## Online client (tools/nettest.ps1 -Scenario nettoys): walks to the nearest free fighter toy and
## possesses it over the network, fights with it (checks the replicated HUD / moves), then films
## bot-driven fighters on the server and logs which replicated moves the client saw.
func sc_nettoys(dev: Node) -> void:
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
	await dev.wait(1.5)
	var p := m.get_participant(Net.my_pid)
	var rc: RemoteController = dev.script_controller(p)
	# watch every fighter's replicated move counters from now on
	var starts := {}
	var blocks := {}
	var last_seq := {}
	var watch := func() -> void:
		for n in m.pawns_root.get_children():
			var f := n as FighterToy
			if f == null or not f.alive:
				continue
			var key := f.get_instance_id()
			var seq := f.act_seq * 100 + f.mv_seq
			if last_seq.has(key) and last_seq[key] != seq:
				starts[f.kind] = int(starts.get(f.kind, 0)) + 1
			last_seq[key] = seq
			if f.fstate & 1 != 0:
				blocks[f.kind] = int(blocks.get(f.kind, 0)) + 1
	# walk to the nearest free fighter and jump in
	var target: FighterToy = null
	var mine: Pawn = null
	var press_t := -9.0
	t = 0.0
	while t < 22.0:
		watch.call()
		var me := p.pawn
		if me and me is FighterToy:
			mine = me
			break
		if me and is_instance_valid(me):
			if target == null or not is_instance_valid(target) or not target.alive or target.participant != null:
				target = null
				var best := INF
				for n in m.pawns_root.get_children():
					var f := n as FighterToy
					if f and f.alive and f.participant == null and absf(f.global_position.y - me.global_position.y) < 4.0:
						var d := f.global_position.distance_to(me.global_position)
						if d < best:
							best = d
							target = f
			if target:
				var to := target.global_position - me.global_position
				rc.set_aim(atan2(-to.x, -to.z), 0.0)
				rc.state.move = Vector2(0, 1)
				rc.state.sprint = to.length() > 8.0
				rc.state.jump = fmod(t, 1.6) < 0.2 and me.velocity.length() < 2.0
				if to.length() < target.possess_radius * 0.75 and t - press_t > 1.2:
					press_t = t
					rc.state.possess = true
		await dev.wait(0.2)
		t += 0.2
	rc.state.move = Vector2.ZERO
	rc.state.sprint = false
	rc.state.jump = false
	if mine == null:
		dev.log_line("FAIL: could not reach a free fighter toy (pawn %s)" % (p.pawn.kind if p.pawn else "none"))
	else:
		dev.log_line("client possessed a %s after %.1fs" % [mine.kind, t])
		await dev.wait(1.0)
		var hud0: String = mine.call("ammo_text")
		for v in m.views:
			v.hud.visible = false
		var h := mine.tps_pivot.y * 0.5
		rc.state.fire = true
		await _film(dev, mine, Vector3(5.0, h + 1.5, 6.0), h, 8, 0.08, "client_%s_fire" % mine.kind, 4)
		rc.state.fire = false
		await dev.wait(0.4)
		rc.state.alt_fire = true
		await dev.wait(0.1)
		await _film(dev, mine, Vector3(5.0, h + 1.5, 6.0), h, 4, 0.08, "client_%s_alt" % mine.kind, 4)
		rc.state.alt_fire = false
		await dev.wait(5.0)
		dev.log_line("client %s hud before '%s' after '%s' hp %.0f" % [mine.kind, hud0, mine.call("ammo_text"), mine.health])
		rc.state.possess = true
		await dev.wait(0.6)
	# film fighters driven by the server's bots
	var filmed := {}
	t = 0.0
	while t < 22.0 and filmed.size() < 3:
		watch.call()
		for n in m.pawns_root.get_children():
			var f := n as FighterToy
			if f == null or not f.alive or f.participant == null or filmed.has(f.kind) or f == mine:
				continue
			if f.act == 0 and f.mv == 0 and Vector2(f.velocity.x, f.velocity.z).length() < 2.0:
				continue
			filmed[f.kind] = true
			var h := f.tps_pivot.y * 0.5
			dev.log_line("filming remote %s act %d mv %d fstate %d hud '%s'" % [f.kind, f.act, f.mv, f.fstate, f.call("ammo_text")])
			await _film(dev, f, Vector3(h * 1.6 + 3.0, h + 1.5, h * 1.6 + 3.0), h, 8, 0.08, "remote_" + f.kind, 4)
			break
		await dev.wait(0.25)
		t += 0.25
	dev.log_line("client saw move starts %s, blocking frames %s" % [str(starts), str(blocks)])
	dev.log_line("score: %s | pawns: %d" % [m.mode.hud_text(p), m.pawns_root.get_child_count()])


## Pirate: limping peg-leg gait, cork shots, re-corking, cutlass slash.
func sc_anim_pirate(dev: Node) -> void:
	var m := await _roster_studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	var pr := await _roster_take(dev, m, p, rc, "pirate", Vector3(-50, 0.1, 0))
	await _roster_gaits(dev, rc, pr, Vector3(-50, 0.1, 0), Vector3(0, 3.0, 11.0), 2.8)
	_teleport(pr, Vector3(-40, 0.1, 0))
	rc.set_aim(-PI * 0.5, 0.05)
	await _gw(0.6)
	Engine.time_scale = 0.3
	rc.state.fire = true
	await _film(dev, pr, Vector3(6.0, 4.0, -6.5), 3.6, 8, 0.06, "pirate_fire", 4)
	await _gw(1.5)
	await _film(dev, pr, Vector3(5.0, 4.0, -6.0), 3.6, 8, 0.12, "pirate_recork", 4)
	rc.state.fire = false
	await _gw(0.5)
	rc.state.alt_fire = true
	await _gw(0.02)
	rc.state.alt_fire = false
	await _film(dev, pr, Vector3(6.5, 4.0, 6.5), 3.2, 8, 0.04, "pirate_slash", 4)
	Engine.time_scale = 1.0
	await _gw(0.5)
	var ted := _toy(m, "teddy")
	_teleport(pr, ted.global_position + Vector3(-14.0, 0.1, 0))
	rc.set_aim(-PI * 0.5, -0.05)
	await _gw(0.8)
	var hp := ted.health
	rc.state.fire = true
	await _gw(2.5)
	rc.state.fire = false
	dev.log_line("corks: teddy lost %.0f hp in 2.5 s; hud '%s'" % [hp - ted.health, pr.call("ammo_text")])


## Bots in the bedroom (team battle): which fighters they ride, which moves they use (replicated
## move starts), how long knights keep the shield up; films a few bot fights up close.
func sc_roster_bots(dev: Node) -> void:
	var dur := float(dev.args.get("dur", "60"))
	var m: Match = await dev.start_match({"mode": str(dev.args.get("mode", "tdm")), "bots": int(dev.args.get("n", "10")), "bot_skill": 0.6})
	var me := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(me)
	me.trooper.invulnerable_time = 9999.0
	_teleport(me.trooper, Vector3(0, 0.5, -54))
	for v in m.views:
		v.hud.visible = false
	var secs := {}
	var moves := {}
	var blocks := {}
	var last := {}
	var filmed := {}
	var t := 0.0
	while t < dur:
		await _gw(0.25)
		t += 0.25
		me.trooper.invulnerable_time = 9999.0 if me.trooper else 0.0
		for p in m.participants:
			var f := p.pawn as FighterToy
			if not p.is_bot or f == null or not is_instance_valid(f):
				continue
			secs[f.kind] = float(secs.get(f.kind, 0.0)) + 0.25
			var key := f.get_instance_id()
			var seq := f.act_seq * 100 + f.mv_seq
			if last.has(key) and last[key] != seq:
				moves[f.kind] = int(moves.get(f.kind, 0)) + 1
			last[key] = seq
			if f.fstate & 1 != 0 and f.kind == "knight":
				blocks[f.kind] = float(blocks.get(f.kind, 0.0)) + 0.25
			if t > 8.0 and not filmed.has(f.kind) and (f.act != 0 or f.mv != 0) and filmed.size() < 5:
				filmed[f.kind] = true
				var h := f.tps_pivot.y * 0.5
				await _film(dev, f, Vector3(h * 1.8 + 3.0, h + 2.0, h * 1.8 + 3.0), h, 4, 0.15, "bot_" + f.kind, 4)
	var lines: Array[String] = []
	for p in m.participants:
		lines.append("%s k=%d d=%d pawn=%s" % [p.name, p.kills, p.deaths, p.pawn.kind if p.pawn and is_instance_valid(p.pawn) else "-"])
	dev.log_line("\n".join(lines))
	dev.log_line("fighter seconds %s" % str(secs))
	dev.log_line("fighter moves %s, knight shield-up seconds %s" % [str(moves), str(blocks)])


## Wrecked toys break into their real (per-bone) parts.
func sc_anim_wreck(dev: Node) -> void:
	var m := await _studio(dev)
	await _gw(0.8)
	for kind in ["racer", "doll", "tank"]:
		var toy := _toy(m, kind)
		if toy == null:
			continue
		var at := toy.global_position
		dev.camera_at(0, at + Vector3(9, 7, -11), at + Vector3(0, 1.5, 0))
		await _gw(0.2)
		toy.take_damage(9999.0, -1)
		var imgs: Array[Image] = []
		for k in 3:
			await _gw(0.18)
			await _snap(imgs, 0.8)
		_save_sheet(dev, imgs, 3, "wreck_" + kind)


## Fighters wrecked: they break into their (charred) per-bone parts.
func sc_roster_wreck(dev: Node) -> void:
	var m := await _roster_studio(dev)
	var p := m.local_participants()[0]
	_teleport(p.trooper, Vector3(-55, 0.05, -40))
	await _gw(0.8)
	for kind in ROSTER:
		var toy := _toy(m, kind)
		if toy == null:
			continue
		var at := toy.global_position
		dev.camera_at(0, at + Vector3(8, 7, -12), at + Vector3(0, 2.0, 0))
		await _gw(0.2)
		toy.take_damage(9999.0, -1)
		var imgs: Array[Image] = []
		for k in 3:
			await _gw(0.2)
			await _snap(imgs, 0.8)
		_save_sheet(dev, imgs, 3, "wreck_" + kind)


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
		"locals": _locals(players), "time_limit": dur + 120.0, "score_limit": 99999})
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
		dev.log_line("meshgen keys: " + ", ".join(PackedStringArray(MeshGen._cache.keys().slice(-60))))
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
		MapBuilder._lighting({}, size, root)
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
## Budget runs gate on static/VRAM/nodes/draws, so they start from a fixed seed (bots, toy spawns,
## possession choices, particles' CPU side). --seed=0 = random. tools/shot.ps1 passes --seed=1234 itself.
func _bench_seed(dev: Node) -> int:
	var v := int(dev.args.get("seed", "1234"))
	seed(v if v != 0 else randi())
	dev.log_line("bench seed: %s" % (str(v) if v != 0 else "random"))
	return v


func sc_budget(dev: Node) -> void:
	var players := int(dev.args.get("players", "1"))
	var dur := float(dev.args.get("dur", "40"))
	_bench_seed(dev)
	var m: Match = await dev.start_match({"mode": "tdm", "bots": int(dev.args.get("n", "10")), "bot_skill": 0.6, "locals": _locals(players), "time_limit": dur + 120.0, "score_limit": 99999,
		"seed": int(dev.args.get("seed", "1234"))})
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
		"objs": dev.peaks.objs, "draws": dev.peaks.draws, "shaders": bd.draw_shaders, "max_tex_dim": max_dim,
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


## The menu's top screen, or null when the menu is gone (a pad press landed in a match).
func _ui_top() -> Control:
	var m := _ui_menu()
	return m.top() if m else null


## Back to the main menu's Home if a blind pad sequence left it (release exports crashed on the null menu).
func _ui_ensure_menu(dev: Node, why: String) -> void:
	if _ui_menu() != null:
		return
	dev.log_line("ui: menu left during %s (scene=%s): back to the menu" % [why, get_tree().current_scene.name if get_tree().current_scene else "none"])
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
	await dev.wait(3.0)
	if _ui_menu():
		_ui_menu().show_panel("home")
		await dev.wait(0.5)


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
	var lobby := _ui_top() as LocalLobby
	dev.log_line("lobby slots: %s" % [lobby.slots if lobby else "none"])
	if lobby:
		await _ui_pad(dev, JOY_BUTTON_A, 1)
		await dev.wait(0.3)
		await dev.shot("ui_05b_lobby_ready")
		await _ui_pad(dev, JOY_BUTTON_A, 0)
		await dev.wait(0.7)
		var t6 := _ui_top()
		dev.log_line("after all ready: top=%s" % (t6.get_script().get_global_name() if t6 and t6.get_script() else str(t6)))
		await dev.shot("ui_06_local_setup")
		await _ui_pad(dev, JOY_BUTTON_B)
		await dev.wait(0.4)
		await _ui_key(dev, KEY_ESCAPE)   # the keyboard isn't in the lobby: Esc leaves it
		await dev.wait(0.5)
	await _ui_ensure_menu(dev, "the local lobby")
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
	var om := _ui_top() as OnlineMenu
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
	await _ui_ensure_menu(dev, "the online menu")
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
	var sm := _ui_top() as SettingsMenu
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
	await _ui_ensure_menu(dev, "settings")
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
	# ride a fighter toy for a moment (its controls show in the ammo card), then hop out again
	var fighter: Pawn = null
	for n in m.get_tree().get_nodes_in_group("toys"):
		var tp := n as Pawn
		if tp.alive and tp.occupant == null and tp.kind in ["knight", "ninja", "pirate", "monkey", "dino", "teddy", "doll"]:
			fighter = tp
			break
	if fighter and p.trooper:
		var hc := p.controller
		var rc: RemoteController = dev.script_controller(p)
		_teleport(p.trooper, fighter.global_position + fighter.global_basis.x * 3.0)
		await dev.wait(0.3)
		rc.state.possess = true
		await dev.wait(1.2)
		dev.log_line("riding: %s" % (p.pawn.kind if p.pawn else "none"))
		await dev.shot("ui_m3b_in_toy")
		rc.state.possess = true
		await dev.wait(0.6)
		p.controller = hc
		rc.queue_free()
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
## Close-up of the small effect meshes (chips, pages, impact chips, sparks, burst) for look checks.
func sc_chipshot(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	await dev.wait(0.5)
	for v in m.views:
		v.hud.visible = false
	var at := Vector3(6, 2, 6)
	dev.camera_at(0, at + Vector3(0, 2.5, 9), at + Vector3(0, 1.0, 0))
	await dev.wait(0.3)
	Particles.chips(at + Vector3(-3, 0, 0), "splinter", Color(0.8, 0.6, 0.4), 24, 6.0)
	Particles.chips(at, "page", Color.WHITE, 24, 5.0)
	Particles.chips(at + Vector3(3, 0, 0), "shard", Color(0.2, 0.55, 0.95), 24, 6.0)
	Fx.impact(at + Vector3(-1.5, 2.5, 0), Vector3.UP, false, false)
	Fx.impact(at + Vector3(1.5, 2.5, 0), Vector3.UP, true, false)
	Fx.burst(at + Vector3(0, 3.5, 0), Color(1.0, 0.3, 0.8), 0.6, false)
	await dev.wait(0.18)
	await dev.shot("chips_a")
	await dev.wait(0.25)
	await dev.shot("chips_b")


## ReflectionProbe create/free loop (engine leak check): --n=probes, --frames=frames each probe lives.
## The exit log reports "N RIDs of type Texture were leaked" if freeing a probe leaks.
func sc_probeleak(dev: Node) -> void:
	var root := Node3D.new()
	get_tree().root.add_child(root)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	MeshGen.rbox(Vector3(40, 1, 40), 0.2, Mats.matte(Color(0.8, 0.8, 0.8)), Vector3(0, -0.5, 0), root)
	var mode := str(dev.args.get("mode", "always"))
	for i in int(dev.args.get("n", "5")):
		var probe := ReflectionProbe.new()
		probe.size = Vector3(40, 20, 40)
		probe.update_mode = ReflectionProbe.UPDATE_ONCE if mode == "once" else ReflectionProbe.UPDATE_ALWAYS
		root.add_child(probe)
		await dev.frames(int(dev.args.get("frames", "30")))
		probe.queue_free()
		await dev.frames(5)
	dev.log_line("probeleak %s" % dev.fmt_snapshot(dev.snapshot()))


## Main-menu diorama from a fixed orbit position (before/after look comparisons).
func sc_menucmp(dev: Node) -> void:
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
	await dev.wait(0.5)
	var menu := get_tree().current_scene
	menu.set_process(false)
	for o in [0.0, 2.0]:
		menu.set("_orbit", o)
		menu.call("_process", 0.0)
		await dev.wait(2.5)
		await dev.shot("menucmp_%d" % int(o))

## Exit-leak probe: open one menu screen and quit (--panel=home|setup|settings|online|lobby).
func sc_ui_leak(dev: Node) -> void:
	if dev.args.has("lang"):
		Settings.language = str(dev.args.get("lang"))
		Settings.apply_locale()
	if dev.args.has("reset"):
		_ui_reset(dev)
	Settings.title_seen = true
	var p := str(dev.args.get("panel", "home"))
	if p == "none":
		await dev.wait(float(dev.args.get("t", "2")))
		return
	if p == "match":
		await dev.start_match({"mode": "tdm", "bots": 2})
		await dev.wait(2.0)
		return
	if p == "dio":
		var root := Control.new()
		get_tree().root.add_child(root)
		var svc := SubViewportContainer.new()
		svc.stretch = true
		root.add_child(svc)
		var vp := SubViewport.new()
		svc.add_child(vp)
		var w := Node3D.new()
		vp.add_child(w)
		MapBuilder.build(MapLibrary.get_map("bedroom"), w)
		for t in ["tank", "knight", "dino"]:
			var toy := ToyRegistry.create(t)
			w.add_child(toy)
		var cam := Camera3D.new()
		w.add_child(cam)
		cam.current = true
		await dev.wait(2.0)
		return
	if p == "title" or p == "title_nolambda":
		var c3 := Control.new()
		get_tree().root.add_child(c3)
		var ts := MainMenu.TitleScreen.new()
		if p == "title":
			ts.done.connect(func() -> void: dev.log_line("done"))
		c3.add_child(ts)
		await dev.wait(1.0)
		return
	if p == "logo":
		var c := Control.new()
		get_tree().root.add_child(c)
		c.add_child(MainMenu.ToyLogo.new())
		await dev.wait(1.0)
		return
	if p == "hint":
		var c2 := Control.new()
		get_tree().root.add_child(c2)
		c2.add_child(HintBar.make([HintBar.accept()]))
		await dev.wait(1.0)
		return
	if p.begins_with("load:"):
		var scr: Script = load("res://src/ui/%s.gd" % p.substr(5))
		dev.log_line("loaded %s" % scr)
		await dev.wait(0.5)
		return
	if p == "toys":
		var w := Node3D.new()
		get_tree().root.add_child(w)
		for t in ToyRegistry.available():
			var toy := ToyRegistry.create(t)
			w.add_child(toy)
			toy.position = Vector3(randf() * 20, 0, randf() * 20)
		await dev.wait(2.0)
		w.queue_free()
		await dev.wait(0.5)
		return
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
	await dev.wait(3.0)
	if p == "lobby":
		_ui_menu()._open_setup(2, "")
	elif p != "home":
		_ui_menu().show_panel(p)
	await dev.wait(1.5)


# --- switch ---
# Switch 1 optimisation (switch agent). See docs/PERFORMANCE.md, section "Switch 1".
#   shot.ps1 -Scenario switchbench -Low [-Resolution 960x540] [-Extra "--players=4"] -OutName sb_low_1p_720
# Fixed seed, 8 bots, fixed spectator cameras (each split-screen pane shows a different one), then a
# third-person view following a bot. Prints a per-view table and one "SWITCHBENCH SUMMARY" line.

const SB_CAMS := [
	["overview", Vector3(40, 72, 42), Vector3(-10, 4, -10)],
	["floor_north", Vector3(-6, 3.5, 44), Vector3(4, 4, -20)],
	["bed", Vector3(-22, 30, 32), Vector3(-52, 14, 4)],
	["floor_west", Vector3(62, 3.0, 8), Vector3(-40, 5, -2)],
	["desk", Vector3(30, 36, -18), Vector3(40, 28, -46)],
	["castle", Vector3(12, 10, 52), Vector3(30, 6, 30)],
	["shelf", Vector3(36, 30, 14), Vector3(66, 30, 14)],
	["floor_south", Vector3(-34, 4, -44), Vector3(20, 3, 40)],
]


func sc_switchbench(dev: Node) -> void:
	var players := int(dev.args.get("players", "1"))
	var hold := float(dev.args.get("hold", "3.5"))
	var seed_v := int(dev.args.get("seed", "1234"))
	seed(seed_v)
	var t0 := Time.get_ticks_msec()
	var m: Match = await dev.start_match({"mode": "tdm", "bots": int(dev.args.get("n", "8")), "bot_skill": 0.6, "seed": seed_v,
		"locals": _locals(players), "time_limit": 999.0, "score_limit": 99999})
	var load_ms := Time.get_ticks_msec() - t0
	for p in m.local_participants():
		dev.script_controller(p)
		p.trooper.invulnerable_time = 99999.0
	var bench := SwitchBench.new()
	dev.add_child(bench)
	var vps: Array = [get_viewport()]
	for v in m.views:
		vps.append(v.viewport)
	bench.watch(vps)
	var ncam := SB_CAMS.size()
	for i in m.views.size():
		var c: Array = SB_CAMS[(i * 2) % ncam]
		dev.camera_at(i, c[1], c[2])
	await dev.wait(float(dev.args.get("warm", "6")))
	var all: Array = []
	var all_ticks: Array = []
	var rows: Array[String] = []
	var views := ncam + 1
	for k in views:
		var label := "follow_bot"
		if k < ncam:
			label = SB_CAMS[k][0]
			for i in m.views.size():
				var c: Array = SB_CAMS[(k + i * 2) % ncam]
				dev.camera_at(i, c[1], c[2])
		else:
			var bots: Array = m.participants.filter(func(p: Participant) -> bool: return p.is_bot)
			for i in m.views.size():
				m.views[i].rig.participant = bots[i % bots.size()]
				dev.camera_release(i)
		for p in m.local_participants():
			if p.trooper:
				p.trooper.invulnerable_time = 99999.0
		await dev.wait(0.6)
		bench.reset()
		bench.recording = true
		await dev.wait(hold if k < ncam else hold * 2.0)
		bench.recording = false
		var fr: Array = bench.frames.duplicate()
		var tk: Array = bench.ticks_log.duplicate()
		all.append_array(fr)
		all_ticks.append_array(tk)
		rows.append(SwitchBench.row(label, fr, tk))
		if not dev.args.has("noshots"):
			await dev.shot("sb_%d_%s" % [k, label])
	dev.ws_now()
	var s: Dictionary = dev.snapshot()
	var bd: Dictionary = dev.breakdown("switchbench")
	var res := get_window().size
	dev.log_line("SWITCHBENCH renderer=%s quality=%d players=%d window=%dx%d render_scale=%.2f scaling_mode=%d pane=%s bots=%d load_ms=%d frames=%d" % [
		RenderingServer.get_current_rendering_method(), Settings.quality, players, res.x, res.y, Settings.render_scale,
		m.views[0].viewport.scaling_3d_mode, str(m.views[0].viewport.size), int(m.config.get("bots", 0)), load_ms, all.size()])
	dev.log_line(SwitchBench.HEADER)
	for r in rows:
		dev.log_line(r)
	dev.log_line(SwitchBench.row("ALL", all, all_ticks))
	dev.log_line("SWITCHBENCH SUMMARY q=%d p=%d res=%dx%d | draws=%d vis=%d shadow=%d canvas=%d peak=%d | prims=%dk vis=%dk shadow=%dk peak=%dk | objs=%d | cpu=%.2f proc=%.2f scene_proc=%.2f phys_script=%.2f phys_engine=%.2f render_cpu=%.2f gpu=%.2f (p90 proc=%.2f phys=%.2f gpu=%.2f) fps=%.0f | mem=%.0f vid=%.0f tex=%.0f buf=%.0f ws=%.0f | nodes=%d objs_total=%d pipelines=%d shaders=%d meshes=%d mesh_inst=%d verts=%dk | load_ms=%d" % [
		Settings.quality, players, res.x, res.y,
		roundi(SwitchBench.mean(all, "draws")), roundi(SwitchBench.mean(all, "d_vis")), roundi(SwitchBench.mean(all, "d_shadow")), roundi(SwitchBench.mean(all, "d_canvas")), roundi(SwitchBench.peak(all, "draws")),
		roundi(SwitchBench.mean(all, "prims") / 1000.0), roundi(SwitchBench.mean(all, "p_vis") / 1000.0), roundi(SwitchBench.mean(all, "p_shadow") / 1000.0), roundi(SwitchBench.peak(all, "prims") / 1000.0),
		roundi(SwitchBench.mean(all, "objs")),
		SwitchBench.cpu_ms(all, all_ticks), SwitchBench.median(all, "proc"), SwitchBench.median(all, "scene_proc"), SwitchBench.median(all_ticks, "scene_phys"),
		SwitchBench.median(all_ticks, "phys_eng"), SwitchBench.median(all, "render_cpu"), SwitchBench.median(all, "gpu"),
		_sb_pct(all, "proc", 0.9), _sb_pct(all_ticks, "phys", 0.9), _sb_pct(all, "gpu", 0.9), all.size() / maxf(float(views - 1) * hold + hold * 2.0, 1.0),
		s.mem, s.vid, s.tex, s.buf, s.ws, s.nodes, s.objs, s.pipelines, bd.draw_shaders, bd.meshes, bd.mesh_instances, bd.verts / 1000, load_ms])


func _sb_pct(list: Array, key: String, q: float) -> float:
	if list.is_empty():
		return 0.0
	var vals: Array = []
	for f: Dictionary in list:
		vals.append(float(f[key]))
	vals.sort()
	return vals[clampi(int(vals.size() * q), 0, vals.size() - 1)]


## Draw-call census: what the visible meshes are (room shell, static props, physics props, pawns...).
func sc_drawcensus(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": int(dev.args.get("n", "0"))})
	var wb := m.world_root.get_node_or_null("WorldBatch") as WorldBatch
	for i in 4:
		dev.log_line("census t=%d batched bodies: %d" % [i, wb.batched_bodies() if wb else -1])
		await dev.wait(1.0)
	var cats := {}
	var mats := {}
	var stack: Array[Node] = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is GeometryInstance3D) or not (n as Node3D).is_visible_in_tree():
			continue
		var gi := n as GeometryInstance3D
		var cat := "other"
		var p := n.get_parent()
		while p and p != m:
			if p is Pawn:
				cat = "pawn"
				break
			if p is RigidBody3D:
				cat = "physprop"
				break
			if p is StaticBody3D and p.get_parent() and p.get_parent().name == "Props":
				cat = "staticprop"
				break
			if p.name == "Room":
				cat = "room"
				break
			if p.name == "Props":
				cat = "props_other"
				break
			p = p.get_parent()
		var tris := 0
		var surfs := 1
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var mesh := (n as MeshInstance3D).mesh
			surfs = mesh.get_surface_count()
			for s in surfs:
				if mesh is ArrayMesh:
					var ic := (mesh as ArrayMesh).surface_get_array_index_len(s)
					tris += (ic if ic > 0 else (mesh as ArrayMesh).surface_get_array_len(s)) / 3
		elif n is MeshInstance3D:
			continue
		var key := cat + ("_shadow" if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else "_noshadow")
		var e: Dictionary = cats.get(key, {"inst": 0, "surf": 0, "tris": 0})
		e.inst += 1
		e.surf += surfs
		e.tris += tris
		cats[key] = e
		var mat := gi.material_override
		var mk := cat + ":" + (mat.get_class() + ("/" + (mat as ShaderMaterial).shader.resource_path.get_file() if mat is ShaderMaterial and (mat as ShaderMaterial).shader else "") if mat else n.get_class())
		mats[mk] = int(mats.get(mk, 0)) + 1
	for k in cats:
		dev.log_line("census %-22s inst=%4d surfaces=%4d tris=%7d" % [k, cats[k].inst, cats[k].surf, cats[k].tris])
	var seen_kinds := {}
	for n in m.get_tree().get_nodes_in_group("pawns"):
		var pw := n as Pawn
		if pw.rig == null or seen_kinds.has(pw.kind):
			continue
		seen_kinds[pw.kind] = true
		var vc := 0
		var std := 0
		var other := 0
		for sm in pw.rig.slot_mats:
			if sm.has_meta("vc_key"):
				vc += 1
			elif sm is StandardMaterial3D:
				std += 1
			else:
				other += 1
		dev.log_line("census rig %-8s slots=%d (vc toy %d, standard %d, other %d) meshes=%d" % [pw.kind, pw.rig.slot_mats.size(), vc, std, other, pw.rig.instances.size()])
	var ml: Array = []
	for k in mats:
		ml.append([mats[k], k])
	ml.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for e in ml.slice(0, 30):
		dev.log_line("census mat %4d %s" % [e[0], e[1]])


## CPU sweep: what each group of nodes costs per frame / per physics tick (switchbench probe).
## Turns groups off one at a time (cumulative) and logs the drop.
func sc_cpusweep(dev: Node) -> void:
	var players := int(dev.args.get("players", "1"))
	var m: Match = await dev.start_match({"mode": "tdm", "bots": int(dev.args.get("n", "8")), "bot_skill": 0.6, "seed": 1234,
		"locals": _locals(players), "time_limit": 999.0, "score_limit": 99999})
	for p in m.local_participants():
		dev.script_controller(p)
		p.trooper.invulnerable_time = 99999.0
	var bench := SwitchBench.new()
	dev.add_child(bench)
	var vps: Array = [get_viewport()]
	for v in m.views:
		vps.append(v.viewport)
	bench.watch(vps)
	for i in m.views.size():
		dev.camera_at(i, Vector3(-6, 3.5, 44), Vector3(4, 4, -20))
	await dev.wait(5.0)
	var resting := 0
	var idle := 0
	var info: Array[String] = []
	for n in m.get_tree().get_nodes_in_group("toys"):
		var pw := n as Pawn
		if pw.participant == null:
			idle += 1
			if pw._rest_n >= Pawn.REST_AFTER:
				resting += 1
			else:
				info.append("%s floor=%s v=%s rest=%d" % [pw.kind, pw.is_on_floor(), str(pw.velocity.snapped(Vector3.ONE * 0.001)), pw._rest_n])
	var props_proc := 0
	for n in m.get_tree().get_nodes_in_group("props"):
		if (n as Node).is_physics_processing():
			props_proc += 1
	dev.log_line("cpusweep idle toys %d, resting %d, props still processing %d | %s" % [idle, resting, props_proc, "; ".join(info.slice(0, 12))])
	var steps := ["baseline", "props_phys_off", "sleeping_toys_off", "bots_think_off", "hud_off", "pawn_pose_off", "all_pawns_phys_off"]
	for st: String in steps:
		match st:
			"props_phys_off":
				for n in m.get_tree().get_nodes_in_group("props"):
					(n as Node).set_physics_process(false)
			"sleeping_toys_off":
				for n in m.get_tree().get_nodes_in_group("toys"):
					if (n as Pawn).participant == null:
						(n as Node).set_physics_process(false)
			"bots_think_off":
				for p in m.participants:
					if p.is_bot and p.controller is BotController:
						(p.controller as BotController).set_meta("x", 1)
						p.controller = RemoteController.new()
						m.controllers_root.add_child(p.controller)
						p.controller.participant = p
			"hud_off":
				for v in m.views:
					v.hud.process_mode = Node.PROCESS_MODE_DISABLED
					v.hud.visible = false
			"pawn_pose_off":
				for n in m.get_tree().get_nodes_in_group("pawns"):
					(n as Node).set_process(false)
			"all_pawns_phys_off":
				for n in m.get_tree().get_nodes_in_group("pawns"):
					(n as Node).set_physics_process(false)
		await dev.wait(0.5)
		bench.reset()
		bench.recording = true
		await dev.wait(3.0)
		bench.recording = false
		dev.log_line("cpusweep %-20s %s" % [st, SwitchBench.row(st, bench.frames, bench.ticks_log)])


# --- rooms ---------------------------------------------------------------------------------------------
# The other rooms of the house (rooms branch): kitchen, bathroom, living room.
#   shot.ps1 -Scenario rooms [-Extra "--rooms=kitchen+bathroom,--views=top+table"]   beauty shots, HUD hidden
#   shot.ps1 -Scenario bots -Extra "--map=living_room,--mode=ctf"                    any scenario takes --map=

## Fixed cameras per room: name -> [from, look at]. "top" = top-down layout shot (ceiling clipped).
const ROOM_VIEWS := {
	"bedroom": {
		"overview": [Vector3(40, 72, 42), Vector3(-10, 4, -10)], "window": [Vector3(4, 20, -18), Vector3(4, 46, -56)],
		"door": [Vector3(30, 30, 10), Vector3(44, 40, 56)], "top": [],
	},
	"kitchen": {
		"overview_se": [Vector3(72, 78, 56), Vector3(-20, 8, -20)], "overview_sw": [Vector3(-72, 78, 56), Vector3(20, 8, -20)],
		"top": [], "counter": [Vector3(-74, 38, -44), Vector3(30, 33, -50)], "table": [Vector3(-44, 34, 52), Vector3(0, 26, 16)],
		"floor": [Vector3(66, 3, 44), Vector3(-20, 9, -10)], "fridge": [Vector3(38, 36, -12), Vector3(50, 34, -38)],
		"sink": [Vector3(-14, 46, -28), Vector3(-14, 34, -52)], "stove": [Vector3(24, 44, -26), Vector3(22, 30, -52)],
		"window": [Vector3(-14, 42, -20), Vector3(-14, 58, -62)], "pet": [Vector3(-36, 14, 28), Vector3(-58, 2, 48)],
	},
	"bathroom": {
		"overview_se": [Vector3(50, 76, 40), Vector3(-16, 6, -16)], "overview_ne": [Vector3(50, 76, -40), Vector3(-16, 6, 14)],
		"top": [], "tub": [Vector3(-8, 32, 2), Vector3(-26, 12, -32)], "toilet": [Vector3(14, 26, -6), Vector3(42, 16, -28)],
		"vanity": [Vector3(-12, 42, 14), Vector3(-50, 44, 14)], "floor": [Vector3(34, 3, 34), Vector3(-20, 8, -10)],
		"ducks": [Vector3(-24, 20, -12), Vector3(-24, 12, -34)], "laundry": [Vector3(20, 24, 14), Vector3(46, 14, 38)],
	},
	"living_room": {
		"overview_se": [Vector3(100, 80, 76), Vector3(-30, 8, -20)], "overview_sw": [Vector3(-104, 84, 64), Vector3(30, 4, -30)],
		"top": [], "sofa": [Vector3(-8, 28, 34), Vector3(-50, 18, -8)], "fireplace": [Vector3(-73, 24, 24), Vector3(-102, 20, -10)],
		"tv": [Vector3(40, 26, -8), Vector3(100, 30, -8)], "piano": [Vector3(58, 36, -28), Vector3(68, 30, -74)],
		"floor": [Vector3(86, 3, 44), Vector3(-20, 10, -10)], "hill": [Vector3(34, 32, 30), Vector3(0, 16, -8)],
		"bookcase": [Vector3(-56, 36, 40), Vector3(-71, 32, 80)],
	},
}


func sc_rooms(dev: Node) -> void:
	var rooms: Array = str(dev.args.get("rooms", "kitchen+bathroom+living_room+bedroom")).split("+", false)
	var only: Array = str(dev.args.get("views", "")).split("+", false)
	for room in rooms:
		var tod := str(dev.args.get("tod", "afternoon"))
		var m: Match = await dev.start_match({"mode": str(dev.args.get("mode", "koth")), "bots": 0, "map": room, "time_of_day": tod})
		await dev.wait(1.2)
		for v in m.views:
			v.hud.visible = false
		var me := m.local_participants()[0]
		dev.script_controller(me) # no stray keyboard / pad input (a pause menu would cover the shots)
		var spot: Variant = m.map_data.get("spectator")
		if spot is Array:
			_teleport(me.trooper, MapBuilder.v3(spot))
		var views: Dictionary = ROOM_VIEWS.get(room, {})
		var cam := m.views[0].rig.camera
		var env: Environment = null
		for we in m.find_children("*", "WorldEnvironment", true, false):
			env = (we as WorldEnvironment).environment
		var fog := env != null and env.volumetric_fog_enabled
		for k in views:
			if not only.is_empty() and not (k in only):
				continue
			var vw: Array = views[k]
			if vw.is_empty():
				# top-down layout: far above, near plane past the ceiling (and anything above y = 62)
				var s: Vector3 = m.info.size
				var dist := 400.0
				dev.camera_at(0, Vector3(0, dist, 0.01), Vector3.ZERO)
				cam.near = dist - 62.0
				cam.far = dist + 20.0
				cam.fov = rad_to_deg(2.0 * atan((maxf(s.z * 0.5, s.x * 0.5 * 9.0 / 16.0) + 6.0) / dist))
				if env:
					env.volumetric_fog_enabled = false # 400 units of haze would wash the plan out
			else:
				if env:
					env.volumetric_fog_enabled = fog
				cam.near = 0.05
				cam.far = 900.0
				cam.fov = 72.0
				dev.camera_at(0, vw[0], vw[1])
			await dev.wait(0.5)
			await dev.shot("%s_%s%s" % [room, k, "" if tod == "afternoon" else "_" + tod])
		cam.near = 0.05
		cam.far = 900.0
		dev.log_line("%s: %d physics props, %d toys, nav polys %d" % [room, (m.info.get("props", []) as Array).size(), m.toy_spawners.size(),
			m.nav_region.navigation_mesh.get_polygon_count() if m.nav_region else -1])


## Bedroom identity check for the shell refactor: builds the pre-refactor _room (shots/old_map_builder.gd,
## from `git show 9acee07:src/map/map_builder.gd` minus its class_name) and the current one, merges both
## like MapBuilder.build, and compares meshes per material, colliders, lights, decals and particles.
func sc_roomdiff(dev: Node) -> void:
	var old_path := str(dev.args.get("old", "res://shots/old_map_builder.gd"))
	if not FileAccess.file_exists(old_path):
		dev.log_line("roomdiff: missing %s (git show 9acee07:src/map/map_builder.gd, minus its class_name line)" % old_path)
		return
	var old: Script = load(old_path)
	var room: Dictionary = MapLibrary.bedroom().room
	var size := MapBuilder.v3(room.size)
	var a := Node3D.new()
	var b := Node3D.new()
	get_tree().root.add_child(a)
	get_tree().root.add_child(b)
	old.call("_room", room, size, a)
	MapBuilder._room(room, size, b)
	MeshMerge.merge(a.get_child(0) as Node3D)
	MeshMerge.merge(b.get_child(0) as Node3D)
	var sa := _shell_sig(a)
	var sb := _shell_sig(b)
	var diffs := 0
	for k in sa:
		if not sb.has(k) or str(sa[k]) != str(sb[k]):
			diffs += 1
			dev.log_line("DIFF %s\n  old %s\n  new %s" % [k, str(sa[k]), str(sb.get(k, "-"))])
	for k in sb:
		if not sa.has(k):
			diffs += 1
			dev.log_line("DIFF %s only in new: %s" % [k, str(sb[k])])
	dev.log_line("roomdiff: %d signature groups old, %d new, %d differences -> %s" % [sa.size(), sb.size(), diffs, "IDENTICAL" if diffs == 0 else "DIFFERENT"])
	a.queue_free()
	b.queue_free()
	await dev.wait(0.5)


static func _mat_sig(m: Material) -> String:
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		var parts: Array[String] = [sm.shader.resource_path]
		for p in sm.shader.get_shader_uniform_list():
			parts.append("%s=%s" % [p.name, str(sm.get_shader_parameter(p.name))])
		return ",".join(parts)
	if m is StandardMaterial3D:
		var s := m as StandardMaterial3D
		return "std %s %s %.3f %.3f %s %s" % [s.albedo_color, s.albedo_texture.resource_path if s.albedo_texture else "-", s.roughness, s.emission_energy_multiplier, s.emission, s.shading_mode]
	return str(m)


func _shell_sig(root: Node) -> Dictionary:
	var out := {}
	var meshes := {}
	for n in root.find_children("*", "", true, false):
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).visible:
			var mi := n as MeshInstance3D
			var key := "mesh:" + _mat_sig(mi.material_override) + " shadow=%d" % mi.cast_shadow
			var xf := mi.global_transform
			var acc: Array = meshes.get(key, [0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
			for s in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var cols: Variant = arr[Mesh.ARRAY_COLOR]
				acc[0] += v.size()
				for p in v:
					var w := xf * p
					acc[1] += float(w.x)
					acc[2] += float(w.y)
					acc[3] += float(w.z)
					acc[4] += float(w.length_squared()) * 0.001
				if cols is PackedColorArray:
					for c in cols:
						acc[5] += float(c.r)
						acc[6] += float(c.g)
						acc[7] += float(c.b)
			meshes[key] = acc
		elif n is CollisionShape3D:
			var cs := n as CollisionShape3D
			var k := "col:%s" % str(cs.global_position.snapped(Vector3.ONE * 0.001))
			out[k] = str(cs.shape.get("size") if cs.shape is BoxShape3D else cs.shape)
		elif n.name == "DustMotes":
			continue # moved from the shell to Lighting (light lane): follows the room's sun beam now
		elif n is Light3D or n is Decal or n is GPUParticles3D:
			out["%s:%s" % [n.get_class(), str((n as Node3D).global_position.snapped(Vector3.ONE * 0.001))]] = str((n as Node3D).global_basis)
	for k in meshes:
		var acc: Array = meshes[k]
		out[k] = "verts=%d sum=(%.2f, %.2f, %.2f) sq=%.2f col=(%.2f, %.2f, %.2f)" % acc
	return out


## Nav reachability per room: paths from every spawn to the hill, both flag bases and every toy.
## A target counts as reachable when the path ends within 3 units of it (same level).
func sc_navcheck(dev: Node) -> void:
	var rooms: Array = str(dev.args.get("rooms", "bedroom+kitchen+bathroom+living_room+apartment")).split("+", false)
	for room in rooms:
		var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": room})
		await dev.wait(0.6)
		if m.house != null:
			await _house()._house_navcheck(dev, m) # the connected apartment (house block at the end of this file)
			continue
		var targets := {"hill": m.info.hill.pos}
		for f in m.info.flags:
			targets["flag%d" % f.team] = f.pos
		for i in m.toy_spawners.size():
			var sp: Dictionary = m.toy_spawners[i]
			targets["toy%d_%s" % [i, sp.type]] = (sp.xform as Transform3D).origin
		var bad := 0
		var total := 0
		for s in m.info.spawns:
			var from: Vector3 = (s.xform as Transform3D).origin
			for k in targets:
				var to: Vector3 = targets[k]
				var path := m.nav_path(from, to)
				total += 1
				var end: Vector3 = path[path.size() - 1] if path.size() > 0 else from
				var miss := end.distance_to(to)
				if miss > 3.0:
					bad += 1
					if s.team <= 0 or bad < 40:
						dev.log_line("  %s: spawn t%d %s -> %s %s ends at %s (miss %.1f)" % [room, s.team, str(from.snapped(Vector3.ONE)), k, str(to.snapped(Vector3.ONE)), str(end.snapped(Vector3.ONE)), miss])
		dev.log_line("navcheck %s: %d/%d paths reach their target (%d polys)" % [room, total - bad, total, m.nav_region.navigation_mesh.get_polygon_count()])
		for probe in str(dev.args.get("probe", "")).split("/", false):
			var pv := MapBuilder.v3(Array(probe.split(":")).map(func(x: String) -> float: return float(x)))
			dev.log_line("  probe %s closest nav point %s" % [str(pv), str(m.nav_closest(pv).snapped(Vector3.ONE * 0.1))])
		for pp in str(dev.args.get("paths", "")).split("/", false):
			var ends: Array = pp.split(">")
			var a := MapBuilder.v3(Array(ends[0].split(":")).map(func(x: String) -> float: return float(x)))
			var z := MapBuilder.v3(Array(ends[1].split(":")).map(func(x: String) -> float: return float(x)))
			var path := m.nav_path(a, z)
			var pts: Array[String] = []
			for q in path:
				pts.append(str(q.snapped(Vector3.ONE * 0.5)))
			dev.log_line("  path %s -> %s: %s" % [str(a), str(z), " ".join(pts)])


## Map build time per room (CPU, cold then warm mesh cache): builds each room twice into a temporary node.
func sc_buildtime(dev: Node) -> void:
	var rooms: Array = str(dev.args.get("rooms", "bedroom+kitchen+bathroom+living_room")).split("+", false)
	if dev.args.has("props"):
		# per-prop cost (cold), the 12 most expensive of each room
		for room in rooms:
			var costs: Array = []
			var rng := RandomNumberGenerator.new()
			for p in MapLibrary.get_map(room).get("props", []):
				var t0 := Time.get_ticks_usec()
				var body := PropCatalog.build(str(p.type), p.get("params", {}), rng)
				MeshMerge.merge(body)
				costs.append([(Time.get_ticks_usec() - t0) / 1000.0, str(p.type)])
				body.free()
			costs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
			dev.log_line("props %s: %s" % [room, ", ".join(costs.slice(0, 12).map(func(c: Array) -> String: return "%s %.0f" % [c[1], c[0]]))])
		return
	for room in rooms:
		var times: Array[int] = []
		for i in 2:
			var w := Node3D.new()
			get_tree().root.add_child(w)
			var t0 := Time.get_ticks_usec()
			var info := MapBuilder.build(MapLibrary.get_map(room), w)
			times.append(int((Time.get_ticks_usec() - t0) / 1000))
			var nodes := w.find_children("*", "", true, false).size()
			if i == 1:
				dev.log_line("buildtime %s: cold %d ms, warm %d ms, %d physics props, %d nodes in the built map" % [room, times[0], times[1], (info.props as Array).size(), nodes])
			w.queue_free()
			await dev.wait(0.3)


## Room selection UI: match-setup preview of every built-in room (CTF flags and KOTH hill), the loading
## card, and the room editor starting from each built-in room. --lang=fr for the French strings.
func sc_roomsui(dev: Node) -> void:
	_ui_reset(dev)
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
	await dev.wait(2.5)
	var menu := _ui_menu()
	menu._open_setup(1, "")
	await dev.wait(0.6)
	var setup: MatchSetupScreen = menu.get("_panels")["setup"]
	for i in MapLibrary.BUILTIN.size():
		var room: String = MapLibrary.BUILTIN[i]
		(setup._rows.room as Selector).set_index(i)
		setup._mode = "ctf" if i % 2 == 0 else "koth"
		setup._on_mode()
		await dev.wait(0.4)
		await dev.shot("setup_%s" % room)
	LoadingScreen.open({"mode": "koth", "map": "living_room"})
	await dev.wait(0.5)
	await dev.shot("loading_living_room")
	if LoadingScreen._current:
		LoadingScreen._current.queue_free() # no match follows: close the card by hand
	get_tree().change_scene_to_file("res://src/editor/room_editor.tscn")
	await dev.wait(1.5)
	var ed := get_tree().current_scene
	ed.set("_mouse_mode", false)
	for i in MapLibrary.BUILTIN.size():
		ed.call("_toggle_menu")
		ed.call("_load_default")
		await dev.wait(1.0)
		await dev.shot("editor_%s" % MapLibrary.BUILTIN[i])


# --- tex ---
# Texturing showcase (tex branch). shot.ps1 -Scenario tex [-Extra "--part=props+toys+swatch,--views=a+b,--tod=golden"]
#   props  : macro close-ups of key props and room surfaces (2-12 cm from the surface at toy scale)
#   toys   : every toy type (and the trooper) asleep, portrait + macro
#   swatch : the material library board (Mats.surface presets on spheres and tiles)

const TEX_VIEWS := {
	# name: [camera, look-at]   (1 unit ~ 2.8 cm)
	"block_corner": [Vector3(-8.2, 7.2, -26.0), Vector3(-11.2, 5.6, -29.2)],
	"block_face": [Vector3(-4.5, 3.4, -24.0), Vector3(-6.0, 3.0, -30.5)],
	"desk_edge": [Vector3(30.5, 30.4, -27.5), Vector3(33.0, 28.2, -31.2)],
	"desk_top": [Vector3(44.0, 31.5, -33.0), Vector3(40.0, 28.2, -38.0)],
	"floor_open": [Vector3(-38.0, 3.2, -36.0), Vector3(-44.0, 0.0, -44.0)],
	"floor_corner": [Vector3(-62.0, 5.0, -46.0), Vector3(-71.0, 0.5, -55.0)],
	"floor_macro": [Vector3(-45.0, 1.3, -40.0), Vector3(-46.5, 0.0, -43.0)],
	"skirting": [Vector3(-36.0, 5.0, 46.0), Vector3(-40.0, 3.0, 56.0)],
	"wallpaper": [Vector3(-60.0, 42.0, 40.0), Vector3(-72.0, 44.0, 46.0)],
	"bed_duvet": [Vector3(-44.0, 21.5, 12.0), Vector3(-50.0, 18.0, 6.0)],
	"bed_frame": [Vector3(-30.0, 10.0, 40.0), Vector3(-36.5, 7.0, 43.5)],
	"rug": [Vector3(4.0, 2.4, 9.0), Vector3(6.0, 0.3, 4.0)],
	"curtain": [Vector3(-19.0, 40.0, -44.0), Vector3(-25.5, 38.0, -53.0)],
	"shelf_books": [Vector3(53.0, 23.0, 10.0), Vector3(60.0, 22.0, 14.0)],
	"chest_corner": [Vector3(13.5, 6.5, 31.5), Vector3(9.0, 4.0, 37.0)],
	"chest_front": [Vector3(8.0, 12.0, 27.0), Vector3(2.0, 9.0, 37.0)],
	"lamp": [Vector3(58.5, 33.0, -42.0), Vector3(52.0, 29.5, -48.0)],
	"cup": [Vector3(21.0, 34.0, -43.5), Vector3(25.0, 32.0, -49.0)],
	"crayon_box": [Vector3(17.5, 33.0, -29.0), Vector3(21.0, 31.0, -35.0)],
	"piggy": [Vector3(57.0, 71.0, -1.0), Vector3(65.0, 70.5, 4.0)],
	"ball": [Vector3(13.0, 9.0, 52.0), Vector3(22.0, 6.0, 46.0)],
	"door": [Vector3(36.0, 36.0, 44.0), Vector3(40.0, 34.0, 56.0)],
}


func sc_tex(dev: Node) -> void:
	var parts := str(dev.args.get("part", "props+toys+swatch")).split("+")
	var only := str(dev.args.get("views", ""))
	var m: Match = null
	if "props" in parts or "toys" in parts or "gpu" in parts:
		m = await dev.start_match({"mode": "tdm", "bots": 0, "time_limit": 900.0, "time_of_day": str(dev.args.get("tod", "afternoon"))})
		await dev.wait(1.5)
		for v in m.views:
			v.hud.visible = false
	if "props" in parts:
		for k: String in TEX_VIEWS:
			if only != "" and not (k in only.split("+")):
				continue
			dev.camera_at(0, TEX_VIEWS[k][0], TEX_VIEWS[k][1])
			await dev.wait(0.45)
			await dev.shot("tex_" + k)
	if "toys" in parts:
		var p := m.local_participants()[0]
		var t := p.trooper
		var tp := t.global_position
		var fwd := -t.global_basis.z
		var right := t.global_basis.x
		dev.camera_at(0, tp + fwd * 2.6 + right * 1.0 + Vector3(0, 1.4, 0), tp + Vector3(0, 1.0, 0))
		await dev.wait(0.45)
		await dev.shot("tex_toy_trooper")
		dev.camera_at(0, tp + fwd * 1.1 + right * 0.4 + Vector3(0, 1.45, 0), tp + Vector3(0, 1.25, 0))
		await dev.wait(0.35)
		await dev.shot("tex_toy_trooper_macro")
		for kind in ToyRegistry.available():
			if only != "" and not (kind in only.split("+")):
				continue
			var toy := _toy(m, kind, 1 if kind == "racer" else 0)
			if toy == null:
				continue
			var tf := -toy.global_basis.z
			var tr := toy.global_basis.x
			var h := toy.tps_pivot.y * 0.55
			var size := maxf(toy.tps_distance * 0.6, 5.0)
			dev.camera_at(0, toy.global_position + tf * size + tr * size * 0.6 + Vector3.UP * (h + size * 0.25), toy.global_position + Vector3.UP * h)
			await dev.wait(0.4)
			await dev.shot("tex_toy_" + kind)
			var ms := size * 0.38
			dev.camera_at(0, toy.global_position + tf * ms + tr * ms * 0.7 + Vector3.UP * (h + ms * 0.4), toy.global_position + Vector3.UP * h)
			await dev.wait(0.35)
			await dev.shot("tex_toy_%s_macro" % kind)
	if "gpu" in parts:
		await _tex_gpu(dev, m)
	if "swatch" in parts:
		await _tex_swatch(dev)


## GPU time (ms, viewport timestamps) of fixed bedroom views with the full procedural shaders, then with
## their LOW variants (no procedural noise layers) swapped in at runtime: the cost of the detail layers.
## shot.ps1 -Scenario tex -Extra "--part=gpu"
func _tex_gpu(dev: Node, m: Match) -> void:
	var vp: SubViewport = m.views[0].viewport
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var cams := [[Vector3(40, 72, 42), Vector3(-10, 4, -10)], [Vector3(-4, 5, 30), Vector3(20, 3, -10)], [Vector3(30, 36, -18), Vector3(40, 28, -46)], [Vector3(-38, 3.2, -36), Vector3(-44, 0.0, -44)]]
	var full := Mats.toy_shader()
	var swaps := {full: Mats.low_variant(full), Mats.surface_shader(): Mats.low_variant(Mats.surface_shader()), Mats.wallpaper_shader(): Mats.low_variant(Mats.wallpaper_shader())}
	for pass_i in 2:
		var line := "texgpu %s:" % ("full" if pass_i == 0 else "low-variants")
		for c in cams:
			dev.camera_at(0, c[0], c[1])
			await dev.wait(0.6)
			var acc := 0.0
			for f in 40:
				await RenderingServer.frame_post_draw
				acc += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
			line += " %.2f" % (acc / 40.0)
		dev.log_line(line + " ms")
		if pass_i == 0:
			var stack: Array[Node] = [m]
			while not stack.is_empty():
				var n: Node = stack.pop_back()
				for ch in n.get_children():
					stack.append(ch)
				if n is GeometryInstance3D:
					var mats: Array = [(n as GeometryInstance3D).material_override]
					if n is MeshInstance3D:
						var mi := n as MeshInstance3D
						for si in mi.get_surface_override_material_count():
							mats.append(mi.get_surface_override_material(si))
					for mt in mats:
						if mt is ShaderMaterial and swaps.has((mt as ShaderMaterial).shader):
							(mt as ShaderMaterial).shader = swaps[(mt as ShaderMaterial).shader]
			await dev.wait(2.0)


## Empty bedroom shell (same lighting as the game) for the swatch board.
func _tex_studio_map() -> Dictionary:
	return {
		"name": "Swatch Studio",
		"room": {"size": [144, 92, 112], "wallpaper": ["#9ecbee", "#b3dbf5"], "floor": "laminate"},
		"props": [],
		"toys": [],
		"spawns": [{"team": 0, "pos": [-60, 0, 50], "rot": 0}, {"team": 1, "pos": [60, 0, 50], "rot": 0}],
		"flags": [{"team": 0, "pos": [-64, 0, 52]}, {"team": 1, "pos": [64, 0, 52]}],
		"hill": {"pos": [0, 0.0, 50], "radius": 4.0},
	}


const TEX_FINISH_COLORS := {"gloss": Color(0.92, 0.22, 0.2), "satin": Color(1.0, 0.8, 0.2), "paint": Color(0.97, 0.96, 0.92),
	"matte": Color(0.25, 0.5, 0.92), "soft": Color(0.35, 0.72, 0.3), "metal": Color(0.82, 0.82, 0.85), "leaf": Color(0.35, 0.65, 0.3),
	"rubber": Color(0.16, 0.16, 0.18), "plush": Color(0.72, 0.5, 0.32)}


## One swatch: a bevelled tile standing on the floor (lying flat for floor presets) + a sphere and a
## small cube in front of it (floor presets: mapped on their dominant axis instead of top-down).
func _tex_swatch_item(root: Node3D, mat: Material, at: Vector3, label: String, flat := false, mat_round: Material = null) -> void:
	if flat:
		MeshGen.rbox(Vector3(10.0, 0.5, 8.0), 0.2, mat, at + Vector3(0, 0.25, -1.0), root)
	else:
		MeshGen.rbox(Vector3(8.0, 8.0, 1.2), 0.5, mat, at + Vector3(0, 4.2, 0), root)
	var mr := mat_round if mat_round else mat
	MeshGen.sphere(1.9, mr, at + Vector3(-1.9, 1.9, 3.2), root, 32)
	MeshGen.rbox(Vector3(2.6, 2.6, 2.6), 0.35, mr, at + Vector3(2.2, 1.3, 3.0), root).rotation.y = 0.5
	var l := Label3D.new()
	l.text = label
	l.font_size = 48
	l.pixel_size = 0.02
	l.outline_size = 12
	l.position = at + Vector3(0, 9.4, 0)
	root.add_child(l)


func _tex_swatch(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": _tex_studio_map(), "time_limit": 900.0})
	for v in m.views:
		v.hud.visible = false
	for p in m.participants:
		if p.trooper:
			_teleport(p.trooper, Vector3(-66, 0.05, 52))
	var root := Node3D.new()
	root.name = "Swatches"
	m.add_child(root)
	var only := str(dev.args.get("views", ""))
	# row 1: toy finishes (vertex-coloured toy_plastic shader)
	var items: Array = []
	for f: String in Mats.FINISHES:
		items.append([f, Mats.toy(TEX_FINISH_COLORS.get(f, Color(0.8, 0.8, 0.8)), 0.36 if f != "plush" else 0.8, f)])
	# row 2+: the material library (Mats.surface presets)
	for name: String in Mats.surface_names():
		var flat: bool = (Mats.SURFACES[name] as Dictionary).get("planar", false)
		items.append([name, Mats.surface(name), flat, Mats.surface(name, Color.WHITE, {"planar": false, "plank_rows": 0.0}) if flat else null])
	var per_row := 8
	for i in items.size():
		var row := i / per_row
		var col := i % per_row
		var at := Vector3(-56.0 + col * 16.0, 0.0, -46.0 + row * 18.0)
		_tex_swatch_item(root, items[i][1], at, items[i][0], items[i].size() > 2 and items[i][2], items[i][3] if items[i].size() > 3 else null)
	await dev.wait(1.0)
	for i in items.size():
		var name: String = items[i][0]
		if only != "" and not (name in only.split("+")):
			continue
		var row := i / per_row
		var col := i % per_row
		var at := Vector3(-56.0 + col * 16.0, 0.0, -46.0 + row * 18.0)
		var flat: bool = items[i].size() > 2 and items[i][2]
		if flat:
			dev.camera_at(0, at + Vector3(2.5, 9.5, 9.5), at + Vector3(0, 0.5, 0))
		else:
			dev.camera_at(0, at + Vector3(4.5, 6.0, 13.0), at + Vector3(0, 3.5, 0))
		await dev.wait(0.3)
		await dev.shot("sw_%02d_%s" % [i, name])
		dev.camera_at(0, at + Vector3(-0.6, 3.0, 6.6), at + Vector3(-1.9, 1.9, 3.2))
		await dev.wait(0.25)
		await dev.shot("sw_%02d_%s_macro" % [i, name])
	# packaging & labels row (labels atlas)
	var L := ArtRegions.L
	var pk := Node3D.new()
	root.add_child(pk)
	var pz := -46.0 + ceili(float(items.size()) / per_row) * 18.0
	var boxes := [
		[Vector3(6.4, 8.6, 2.2), [L.cereal_side, L.cereal_side, L.cardboard, L.cardboard, L.cereal_front, L.cereal_front]],
		[Vector3(3.6, 5.4, 3.6), [L.juice, L.juice, L.cardboard, L.cardboard, L.juice, L.juice]],
		[Vector3(3.6, 5.4, 3.6), [L.milk, L.milk, L.cardboard, L.cardboard, L.milk, L.milk]],
		[Vector3(3.2, 4.8, 1.6), [L.shampoo, L.shampoo, L.cardboard, L.cardboard, L.shampoo, L.shampoo]],
		[Vector3(8.4, 6.3, 2.8), [L.toy_box_side, L.toy_box_side, L.cardboard, L.cardboard, L.toy_box, L.toy_box]],
		[Vector3(6.0, 2.0, 2.0), [L.toothpaste, L.toothpaste, L.toothpaste, L.toothpaste, L.toothpaste, L.toothpaste]],
		[Vector3(5.0, 5.0, 5.0), [L.tissue, L.tissue, L.tissue, L.tissue, L.tissue, L.tissue]],
		[Vector3(9.0, 6.0, 3.4), [L.crayon_box_side, L.crayon_box_side, L.cardboard, L.cardboard, L.crayon_box, L.crayon_box]],
	]
	var px := -56.0
	for bx in boxes:
		var sz: Vector3 = bx[0]
		MeshGen.inst(MeshGen.uv_box(sz, 0.15, bx[1]), Mats.labels(), Vector3(px, sz.y * 0.5, pz), pk).rotation.y = 0.25
		px += maxf(sz.x, 4.0) + 5.0
	MeshGen.rbox(Vector3(14, 10, 0.6), 0.2, Mats.surface("paper"), Vector3(px + 6.0, 5.0, pz - 1.0), pk)
	var si := 0
	for k in ["sticker_rocket", "sticker_smile", "sticker_dino", "sticker_rainbow"]:
		var q := MeshGen.inst(MeshGen.atlas_quad(Vector2(4, 4), L[k]), Mats.label_decal(), Vector3(px + 3.0 + (si % 2) * 6.0, 7.4 - (si / 2) * 4.8, pz - 0.6), pk)
		q.rotation.z = (si - 1.5) * 0.12
		si += 1
	await dev.wait(0.5)
	if only == "" or "packaging" in only.split("+"):
		dev.camera_at(0, Vector3(-36, 9, minf(pz + 15, 53.0)), Vector3(-36, 4, pz))
		await dev.wait(0.3)
		await dev.shot("sw_packaging_a")
		dev.camera_at(0, Vector3(-2, 9, minf(pz + 15, 53.0)), Vector3(-2, 4, pz))
		await dev.wait(0.3)
		await dev.shot("sw_packaging_b")
		dev.camera_at(0, Vector3(-55, 7, pz + 6), Vector3(-56, 5, pz))
		await dev.wait(0.3)
		await dev.shot("sw_packaging_macro")
	var rows := ceili(float(items.size()) / per_row) + 1
	for r in rows:
		var rz := -46.0 + r * 18.0
		dev.camera_at(0, Vector3(0, 24, minf(rz + 26.0, 52.0)), Vector3(0, 3, rz))
		await dev.wait(0.3)
		await dev.shot("sw_row%d" % r)


## Working-set cost of ONE shader (fresh process per run, empty scene): --shader=res://path[,--low]
## Logs "texcost <path> ws=+N" after the shader's pipelines are compiled (2 boxes, lit by a sun).
func sc_tex_cost(dev: Node) -> void:
	var root := Node3D.new()
	get_tree().root.add_child(root)
	MapBuilder._lighting({}, Vector3(144, 92, 112), root)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 3, 9)
	cam.current = true
	get_viewport().use_taa = Settings.quality >= 2
	await dev.wait(3.0)
	dev.ws_now()
	var before: Dictionary = dev.snapshot()
	var path := str(dev.args.get("shader", "res://src/core/shaders/toy_plastic.gdshader"))
	var sh: Shader = load(path)
	if Settings.quality == 0:
		sh = Mats.low_variant(sh)
	var mat := ShaderMaterial.new()
	mat.shader = sh
	MeshGen.inst(MeshGen.rounded_box(Vector3(2, 2, 2), 0.3), mat, Vector3(-1.5, 1, 0), root)
	MeshGen.sphere(1.0, mat, Vector3(1.5, 1, 0), root)
	await dev.wait(4.0)
	dev.ws_now()
	var after: Dictionary = dev.snapshot()
	dev.log_line("texcost %s ws=%+.0f vid=%+.0f pipelines=%+d" % [path.get_file(), after.ws - before.ws, after.vid - before.vid, after.pipelines - before.pipelines])


# --- light ---
# Lighting & ambience showcase (light branch). Same fixed cameras for every time of day, then each room
# theme on a stand-in room (the bedroom map with the theme overridden, a bigger size and a moved window,
# proving the lighting adapts to data). Run per tier: High (default), --quality=1 (Medium), -Low.
#   shot.ps1 -Scenario light [-Low] [-Extra "--tod=night+golden,--themes=kitchen,--views=overview+window"]

const LIGHT_VIEWS := {
	"overview": [Vector3(40, 72, 42), Vector3(-10, 4, -10)],
	"window": [Vector3(4, 20, -18), Vector3(4, 46, -56)],
	"floor": [Vector3(-4, 5, 30), Vector3(20, 3, -10)],
	"beam": [Vector3(-52, 18, 30), Vector3(22, 22, -24)],
	"desk": [Vector3(30, 36, -18), Vector3(40, 28, -46)],
	"south": [Vector3(-10, 40, -40), Vector3(30, 24, 56)],
	"bed": [Vector3(-22, 30, 32), Vector3(-52, 14, 4)],
	"toys": [Vector3(16, 6, 28), Vector3(10, 1.5, 36)],
}

## Stand-in rooms for the other house themes: [theme, size, window, room.lights, signature time of day]
const LIGHT_STANDINS := [
	["kitchen", [170, 96, 124], {"x": -26.0, "w": 40.0, "sill": 34.0, "top": 74.0},
		[{"type": "fridge", "pos": [76, 0, -50], "rot": -90}], "morning"],
	["bathroom", [150, 92, 116], {"x": 30.0, "w": 30.0, "sill": 40.0, "top": 72.0}, [], "afternoon"],
	["living_room", [220, 100, 150], {"x": -40.0, "w": 72.0, "sill": 26.0, "top": 82.0},
		[{"type": "fire", "pos": [-108, 0, 10], "rot": 90}, {"type": "tv", "pos": [104, 14, 30], "rot": -90}], "golden"],
]


func _light_list(dev: Node, key: String, all: Array) -> Array:
	var s := str(dev.args.get(key, ""))
	if s == "":
		return all
	return all.filter(func(x: String) -> bool: return x in s.split("+"))


func _light_shoot(dev: Node, m: Match, tag: String, views: Array, scale := Vector3.ONE) -> void:
	for v in m.views:
		v.hud.visible = false
	for k in views:
		var c: Array = LIGHT_VIEWS[k]
		dev.camera_at(0, (c[0] as Vector3) * scale, (c[1] as Vector3) * scale)
		await dev.wait(0.6)
		await dev.shot("light_%s_%s" % [tag, k])


func _light_report(dev: Node, m: Match, tag: String) -> void:
	var mood := Lighting.current
	var lights := []
	for n in m.world_root.get_children():
		if n is Light3D:
			lights.append("%s(%.2f)" % [n.name, (n as Light3D).light_energy])
	var amb := m.world_root.get_node_or_null("Ambience") as Ambience
	var em: Array = amb.emitters.map(func(e: Dictionary) -> String: return e.kind) if amb else []
	# the room's reverb zone must be found by a 3D sound in the room
	var q := PhysicsPointQueryParameters3D.new()
	q.position = Vector3(0, 10, 0)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.collision_mask = Ambience.ZONE_LAYER
	var hits := m.get_world_3d().direct_space_state.intersect_point(q)
	if dev.args.has("lightdump"):
		for n in m.find_children("*", "Light3D", true, false):
			var l := n as Light3D
			dev.log_line("  light %s e=%.2f pos=%s vis=%s shadow=%s range=%s" % [l.get_path(), l.light_energy, str(l.global_position.snapped(Vector3.ONE * 0.1)),
				l.is_visible_in_tree(), l.shadow_enabled, str(l.get("omni_range") if l is OmniLight3D else l.get("spot_range"))])
		for n in m.find_children("SunShafts", "", true, false):
			dev.log_line("  shafts %s vis=%s aabb=%s" % [n.get_class(), (n as Node3D).is_visible_in_tree(), str((n as VisualInstance3D).get_aabb())])
	dev.log_line("LIGHT %s theme=%s tod=%s sun_dir=%s lights=%s ambience=%s reverb_zone=%d fps=%d" % [tag, mood.get("theme"), mood.get("tod"),
		str((mood.get("sun_dir", Vector3.ZERO) as Vector3).snapped(Vector3.ONE * 0.01)), ", ".join(lights), em, hits.size(), Engine.get_frames_per_second()])


func sc_light(dev: Node) -> void:
	var views := _light_list(dev, "views", LIGHT_VIEWS.keys())
	for tod in _light_list(dev, "tod", Lighting.TIMES):
		var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "time_of_day": tod, "time_limit": 900.0})
		await dev.wait(1.5)
		_light_report(dev, m, tod)
		await _light_shoot(dev, m, tod, views)
	for sd in LIGHT_STANDINS:
		var theme: String = sd[0]
		if not theme in _light_list(dev, "themes", ["kitchen", "bathroom", "living_room"]):
			continue
		var map := MapLibrary.bedroom()
		map.room["theme"] = theme
		map.room["size"] = sd[1]
		map.room["window"] = sd[2]
		map.room["lights"] = sd[3]
		map["name"] = "Stand-in " + theme
		var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": map, "time_limit": 900.0,
			"time_of_day": str(dev.args.get("theme_tod", sd[4]))})
		await dev.wait(1.5)
		_light_report(dev, m, theme)
		var s := Vector3(float(sd[1][0]) / 144.0, float(sd[1][1]) / 92.0, float(sd[1][2]) / 112.0)
		var wx: float = sd[2].x
		for k in ["overview", "window", "floor"]:
			if not k in views:
				continue
			var c: Array = LIGHT_VIEWS[k]
			var from: Vector3 = (c[0] as Vector3) * s
			var to: Vector3 = (c[1] as Vector3) * s
			if k == "window":
				from.x = wx
				to.x = wx
			for v in m.views:
				v.hud.visible = false
			dev.camera_at(0, from, to)
			await dev.wait(0.6)
			await dev.shot("light_%s_%s" % [theme, k])


## Frame-time cost of the lighting: fixed cameras, mean frame time over 240 frames each (no bots).
## Compare a normal run with --light_off=shafts+dust+fill+bounce+lamps+grade+fog+vignette (+ambience).
func sc_lightfps(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "time_limit": 900.0, "time_of_day": str(dev.args.get("tod", "afternoon"))})
	for v in m.views:
		v.hud.visible = false
	await dev.wait(2.0)
	var total := 0.0
	for k in ["overview", "beam", "floor", "window"]:
		var c: Array = LIGHT_VIEWS[k]
		dev.camera_at(0, c[0], c[1])
		await dev.wait(1.0)
		var t0 := Time.get_ticks_usec()
		for i in 240:
			await get_tree().process_frame
		var ms := (Time.get_ticks_usec() - t0) / 240000.0
		total += ms
		dev.log_line("FRAME %s %.2f ms (%.0f fps)" % [k, ms, 1000.0 / ms])
	dev.log_line("FRAME mean %.2f ms (%.0f fps) light_off=%s" % [total / 4.0, 4000.0 / total, str(dev.args.get("light_off", "-"))])


# --- anim2 ---------------------------------------------------------------------------------------
# Animation showcase of the anim2 branch. Every part films frame sequences into contact sheets
# (shots/<out>/<part>_<name>.png) so motion can be reviewed from stills.
#   shot.ps1 -Scenario anim2 [-Extra "--part=deaths"]   (parts: classdb deaths fps squash wake emote gaits vehicles knight)

const A2_KINDS := ["tank", "racer", "plane", "doll", "teddy", "robot", "knight", "dino", "monkey", "ninja", "pirate"]


func _a2_map() -> Dictionary:
	var toys: Array = []
	var x := -64.0
	for k in A2_KINDS:
		toys.append({"type": k, "pos": [x, 0.2, 30], "rot": 0})
		x += 12.5
	return {
		"name": "Anim2 Studio",
		"room": {"size": [160, 92, 120], "wallpaper": ["#b9d7a8", "#cfe5c0"], "floor": "laminate"},
		"props": [
			{"type": "book_stack", "pos": [20, 0, -30], "rot": 10, "params": {"count": 4}},
			{"type": "block", "pos": [-20, 0, -26], "rot": 15, "params": {"size": 6.0, "color": 0}},
			{"type": "book", "pos": [-40, 0.3, -12], "rot": 35},
			{"type": "ramp", "pos": [40, 0, -10], "rot": 0, "params": {"length": 30.0, "height": 9.0}},
		],
		"toys": toys,
		"spawns": [{"team": 0, "pos": [-60, 0, -10], "rot": 0}, {"team": 1, "pos": [60, 0, 50], "rot": 0}],
		"flags": [{"team": 0, "pos": [-70, 0, -50]}, {"team": 1, "pos": [70, 0, 50]}],
		"hill": {"pos": [0, 0.0, -45], "radius": 8.0},
	}


func _a2_studio(dev: Node) -> Match:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": _a2_map(), "time_limit": 900.0})
	for v in m.views:
		v.hud.visible = false
	return m


func sc_anim2(dev: Node) -> void:
	var part := str(dev.args.get("part", "all"))
	_a2_classdb(dev)
	var m := await _a2_studio(dev)
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	await _gw(0.8)
	if part == "all" or part == "wake":
		await _a2_wake(dev, m, p, rc)
	if part == "all" or part == "knight":
		await _a2_knight(dev, m, p, rc)
	if part == "all" or part == "slope":
		await _a2_slope(dev, m, p, rc)
	if part == "all" or part == "emote":
		await _a2_emote(dev, m, p, rc)
	if part == "all" or part == "hits":
		await _a2_hits(dev, m, p, rc)
	if part == "all" or part == "gaits":
		await _a2_gaits(dev, m, p, rc)
	if part == "all" or part == "fps":
		await _a2_fps(dev, m, p, rc)
	if part == "all" or part == "deaths":
		await _a2_deaths(dev, m, p, rc)
	Engine.time_scale = 1.0


## Which SkeletonModifier3D nodes this engine build has (we use our own solvers; see ANIMATION.md).
func _a2_classdb(dev: Node) -> void:
	var found: Array[String] = []
	for c in ["SkeletonModifier3D", "LookAtModifier3D", "SpringBoneSimulator3D", "BoneConstraint3D", "TwoBoneIK3D",
			"ChainIK3D", "FABRIK3D", "CCDIK3D", "JacobianIK3D", "SkeletonIK3D", "PhysicalBoneSimulator3D", "RetargetModifier3D"]:
		found.append("%s=%s" % [c, "yes" if ClassDB.class_exists(c) else "no"])
	dev.log_line("classdb: " + " ".join(found))


## Deaths: every toy's knock-out + death throes + break-up, the trooper shot and blasted.
func _a2_deaths(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	if p.pawn and p.pawn != p.trooper:
		rc.state.possess = true # leave any toy an earlier part left us in
		await _gw(0.5)
	_teleport(p.trooper, Vector3(-60, 0.05, -40))
	# earlier parts moved some toys around and made the possessed ones invulnerable: line them up again
	for i in A2_KINDS.size():
		var t := _toy(m, A2_KINDS[i])
		if t:
			t.invulnerable_time = 0.0
			t.velocity = Vector3.ZERO
			_teleport(t, Vector3(-64.0 + 12.5 * i, 0.2, 30))
			t.rotation.y = 0.0
	await _gw(0.8)
	for kind in A2_KINDS:
		var toy := _toy(m, kind)
		if toy == null:
			continue
		var h := toy.tps_pivot.y * 0.5
		if kind == "plane":
			# shot down in flight: lift it into the air first, flying forward
			_teleport(toy, toy.global_position + Vector3(0, 16, -10))
			toy.velocity = Vector3(0, 0, -18)
		var off := Vector3(h * 2.0 + 4.0, h * 0.8 + 2.0, -h * 1.3 - 5.0)
		var dt_film: float = (toy as Toy).death_time() / 7.5
		toy.take_damage(9999.0, -1, toy.global_position + Vector3(3, 1.5, 0), Vector3(-9, 2, 0))
		await _film(dev, toy, off, h * 0.6, 8, dt_film, "deaths_" + kind, 4, true, 0.62)
		await _gw(2.2) # let the fireball and smoke clear before the next one
	# trooper: shot from the front (topples back), then blasted by a grenade from the side (flies)
	for k in 2:
		var tr := p.trooper
		if tr == null or not is_instance_valid(tr):
			await _gw(3.5)
			tr = p.trooper
		if tr == null:
			break
		_teleport(tr, Vector3(-30 + k * 20, 0.05, -10))
		await _gw(0.6)
		tr.invulnerable_time = 0.0
		var imp := Vector3(0, 1, 6) if k == 0 else Vector3(-16, 9, 4)
		tr.take_damage(999.0, -1, tr.global_position + Vector3(0, 1.2, -2), imp)
		await _film(dev, tr, Vector3(5.5, 2.6, 4.5), 0.6, 8, 0.14, "deaths_trooper_%s" % ["shot", "blast"][k], 4, true, 0.55)
		await _gw(3.6)


## First person in every toy: idle, attack frames, alt, walking (the toy's own arms / weapon / barrel).
func _a2_fps(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var only := str(dev.args.get("kind", ""))
	dev.camera_release(0) # earlier parts film with a fixed camera
	p.camera_fps = true
	for kind in A2_KINDS:
		if only != "" and kind != only:
			continue
		var toy := await _possess(dev, m, p, rc, kind)
		if toy == null or p.pawn != toy:
			continue
		toy.invulnerable_time = 9999.0
		_teleport(toy, Vector3(-30, 0.3, -5))
		rc.set_aim(0.0, -0.05)
		await _gw(1.0)
		var imgs: Array[Image] = []
		await _snap(imgs)
		rc.state.fire = true
		for k in 3:
			await _gw(0.11)
			await _snap(imgs)
		rc.state.fire = false
		await _gw(0.5)
		rc.state.alt_fire = true
		await _gw(0.18)
		await _snap(imgs)
		rc.state.alt_fire = false
		rc.state.move = Vector2(0, 1)
		await _gw(0.45)
		await _snap(imgs)
		rc.set_aim(0.0, 0.5)
		await _gw(0.3)
		await _snap(imgs)
		rc.set_aim(0.6, -0.4)
		await _gw(0.05)
		await _snap(imgs)
		rc.state.move = Vector2.ZERO
		rc.set_aim(0.0, 0.0)
		_save_sheet(dev, imgs, 4, "fps_" + kind)
		rc.state.possess = true
		await _gw(0.5)
		rc.state.possess = false
		await _gw(0.3)
	p.camera_fps = false


## Possession: the trooper dives head first into the toy, the toy jolts awake (squash, pop, wobble,
## eyes wide); ejecting, it slumps back to sleep.
func _a2_wake(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	for kind in ["teddy", "tank", "knight"]:
		var toy := _toy(m, kind)
		if toy == null:
			continue
		var h := toy.tps_pivot.y * 0.5
		_teleport(p.trooper, toy.global_position + toy.global_basis.x * 4.0 + Vector3(0, 0, -1.0))
		await _gw(0.6)
		Engine.time_scale = 0.5
		rc.state.possess = true
		await _film(dev, toy, Vector3(h * 1.8 + 6.0, h * 0.9 + 1.5, -h * 1.2 - 6.0), h * 0.7, 8, 0.07, "wake_" + kind, 4, true, 0.62)
		Engine.time_scale = 1.0
		await _gw(0.8)
		rc.state.possess = true
		await _gw(0.8)


## Knight close-ups: visor raised when calm, slammed shut to fight; and a swing from the front.
func _a2_knight(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var toy := await _possess(dev, m, p, rc, "knight")
	if toy == null:
		return
	_teleport(toy, Vector3(0, 0.3, -5))
	rc.set_aim(0.0, 0.0)
	await _gw(3.5)
	var imgs: Array[Image] = []
	for cam in [Vector3(-3.5, 6.2, -6.5), Vector3(-6.5, 5.8, 0.0)]:
		_cam_on(dev, toy, cam, 5.2)
		await _gw(0.1)
		await _snap(imgs, 0.5)
	rc.state.fire = true
	await _gw(0.25)
	rc.state.fire = false
	await _gw(0.6)
	for cam in [Vector3(-3.5, 6.2, -6.5), Vector3(-6.5, 5.8, 0.0)]:
		_cam_on(dev, toy, cam, 5.2)
		await _gw(0.1)
		await _snap(imgs, 0.5)
	_save_sheet(dev, imgs, 2, "knight_visor")
	Engine.time_scale = 0.3
	rc.state.fire = true
	await _film(dev, toy, Vector3(-5.0, 5.0, -9.0), 3.5, 8, 0.08, "knight_combo", 4)
	rc.state.fire = false
	Engine.time_scale = 1.0
	await _gw(0.5)
	rc.state.possess = true
	await _gw(0.6)


## Walking up the ruler ramp: feet tilt to the slope; running a circle: the body banks into the turn;
## a sudden stop: the body rocks back and settles.
func _a2_slope(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var tr := p.trooper
	if tr == null:
		return
	# the ruler ramp runs along +Z from (40, 0, -10) up to (40, 9, 20)
	_teleport(tr, Vector3(40, 0.1, -13))
	rc.set_aim(PI, 0.0)
	await _gw(0.8)
	Engine.time_scale = 0.4
	rc.state.move = Vector2(0, 0.45)
	await _gw(1.2)
	await _film(dev, tr, Vector3(4.2, 0.9, 0.0), 0.5, 8, 0.12, "slope_walk", 4)
	rc.state.move = Vector2.ZERO
	_teleport(tr, Vector3(-10, 0.1, 0))
	await _gw(0.4)
	rc.state.move = Vector2(0, 1)
	rc.state.sprint = true
	var imgs: Array[Image] = []
	for k in 8:
		rc.set_aim(-PI * 0.5 + k * 0.35, 0.0)
		await _gw(0.12)
		_cam_on(dev, tr, Vector3(0.0, 1.3, 5.0).rotated(Vector3.UP, tr.rotation.y), 0.9)
		await _gw(0.02)
		await _snap(imgs, 0.5)
	_save_sheet(dev, imgs, 4, "slope_bank")
	await _gw(0.3)
	rc.set_aim(tr.rotation.y, 0.0)
	await _gw(0.4)
	rc.state.move = Vector2.ZERO
	rc.state.sprint = false
	await _film(dev, tr, Vector3(4.5, 1.2, 0.0).rotated(Vector3.UP, tr.rotation.y + PI * 0.5), 0.9, 8, 0.07, "slope_stop", 4)
	Engine.time_scale = 1.0


## End of the match: winners cheer, losers slump.
func _a2_emote(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var tr := p.trooper
	if tr == null:
		return
	_teleport(tr, Vector3(-40, 0.1, 20))
	rc.set_aim(0.0, 0.0)
	var teddy := await _possess(dev, m, p, rc, "teddy")
	await _gw(0.5)
	rc.state.possess = true
	await _gw(1.0)
	tr = p.trooper
	_teleport(tr, Vector3(-40, 0.1, 20))
	rc.set_aim(PI, 0.0)
	await _gw(1.0)
	for won in [true, false]:
		tr.end_pose(won)
		await _film(dev, tr, Vector3(1.8, 1.6, 3.6), 1.0, 4, 0.12, "emote_trooper_%s" % ("win" if won else "lose"), 4)
		await _gw(0.8)
	tr.emote = 0
	if teddy and is_instance_valid(teddy):
		teddy.end_pose(true)
		var h := teddy.tps_pivot.y * 0.5
		await _film(dev, teddy, Vector3(4.0, h + 2.0, -10.0), h, 4, 0.12, "emote_teddy_win", 4)
		teddy.emote = 0


## Melee impact: the knight's combo on the teddy (hit-stop, flinch, squash and wobble), slow motion.
func _a2_hits(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var teddy := _toy(m, "teddy")
	var knight := await _possess(dev, m, p, rc, "knight")
	if knight == null or teddy == null:
		return
	teddy.health = 99999.0
	_teleport(teddy, Vector3(10, 0.3, -20))
	_teleport(knight, Vector3(10, 0.3, -15.5))
	rc.set_aim(0.0, 0.0)
	await _gw(1.0)
	Engine.time_scale = 0.3
	rc.state.fire = true
	var imgs: Array[Image] = []
	for k in 12:
		dev.camera_at(0, Vector3(19, 6.5, -21), Vector3(10, 3.0, -18))
		await _gw(0.045)
		await _snap(imgs, 0.6)
	rc.state.fire = false
	_save_sheet(dev, imgs, 4, "hits_knight_teddy")
	Engine.time_scale = 1.0
	await _gw(0.6)
	rc.state.possess = true
	await _gw(0.6)


## Trooper locomotion: start (sprung lean), sprint, sudden stop (rock back and settle), from the side.
func _a2_gaits(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var tr := p.trooper
	if tr == null:
		return
	_teleport(tr, Vector3(-50, 0.1, -20))
	rc.set_aim(-PI * 0.5, 0.0)
	await _gw(1.0)
	Engine.time_scale = 0.35
	rc.state.move = Vector2(0, 1)
	rc.state.sprint = true
	await _film(dev, tr, Vector3(0.0, 1.0, 4.6), 0.9, 8, 0.06, "gaits_start", 4)
	await _gw(0.3)
	rc.state.move = Vector2.ZERO
	rc.state.sprint = false
	await _film(dev, tr, Vector3(0.0, 1.0, 4.6), 0.9, 8, 0.07, "gaits_stop", 4)
	Engine.time_scale = 1.0



# --- tex: close-range texel density (texclose) ---
# Toy-height views (1-30 cm from surfaces) for the close-range sharpness pass. Both profiles:
#   shot.ps1 -Scenario texclose [-Low] [-OutName x] [-Extra "--views=a+b,--aa=taa|smaa|fxaa|fsr2|off,--aniso=0..4,--mipbias=-0.5,--gpu,--map=kitchen"]
# --gpu logs the GPU time of every view (viewport timestamps); the overrides are for A/B only.
const TEXCLOSE_VIEWS := {
	"floor_grazing": [Vector3(-34.0, 1.4, -30.0), Vector3(-52.0, 0.2, -48.0)],
	"floor_fps": [Vector3(-36.0, 1.6, -40.0), Vector3(-44.0, 0.0, -46.0)],
	"rug_close": [Vector3(4.0, 1.6, 15.0), Vector3(7.0, 0.2, 9.0)],
	"rug_grazing": [Vector3(-22.0, 1.3, 22.0), Vector3(2.0, 0.3, 4.0)],
	"bed_leg": [Vector3(-31.0, 2.4, 46.5), Vector3(-37.0, 2.4, 41.0)],
	"bed_side": [Vector3(-8.0, 3.0, 31.0), Vector3(-20.0, 4.0, 20.0)],
	"desk_leg": [Vector3(55.5, 2.4, -27.0), Vector3(61.0, 3.4, -32.5)],
	"book_cover": [Vector3(26.5, 6.5, 9.0), Vector3(23.5, 2.2, 3.5)],
	"chest_side": [Vector3(15.0, 2.6, 39.0), Vector3(9.0, 4.5, 44.0)],
	"shelf_spines": [Vector3(55.0, 3.0, 10.0), Vector3(60.0, 5.5, 14.0)],
	"books_floor": [Vector3(-15.5, 2.2, -8.5), Vector3(-22.0, 3.5, -14.0)],
	"skirting": [Vector3(-30.0, 1.8, 50.0), Vector3(-32.0, 3.0, 56.0)],
	"wall_low": [Vector3(-65.0, 2.2, -8.0), Vector3(-72.0, 6.0, -13.0)],
	"blocks": [Vector3(-7.5, 2.4, -24.5), Vector3(-12.0, 3.0, -30.0)],
	"desk_top": [Vector3(31.0, 29.6, -36.5), Vector3(42.0, 28.4, -44.0)],
}


## The other rooms (--map=kitchen | bathroom | living_room): floors, rugs, sofa, cabinets, tub at toy height.
const TEXCLOSE_ROOM_VIEWS := {
	"kitchen": {
		"kitchen_floor": [Vector3(62.0, 1.6, -15.0), Vector3(75.0, 0.2, 0.0)],
		"kitchen_floor_wide": [Vector3(40.0, 1.4, 0.0), Vector3(20.0, 0.4, 40.0)],
		"kitchen_cabinets": [Vector3(-30.0, 4.0, -28.0), Vector3(-38.0, 7.0, -45.0)],
		"kitchen_table": [Vector3(14.0, 4.0, 36.0), Vector3(4.0, 10.0, 20.0)],
	},
	"bathroom": {
		"bath_floor": [Vector3(25.0, 1.6, 20.0), Vector3(35.0, 0.2, 5.0)],
		"bath_floor_wide": [Vector3(30.0, 1.4, 10.0), Vector3(0.0, 0.4, -10.0)],
		"bath_tub": [Vector3(-8.0, 4.0, -14.0), Vector3(-22.0, 7.0, -27.0)],
		"bath_mat": [Vector3(16.0, 2.0, 12.0), Vector3(8.0, 0.2, 6.0)],
	},
	"living_room": {
		"living_rug": [Vector3(10.0, 1.6, 10.0), Vector3(-5.0, 0.2, -5.0)],
		"living_rug_wide": [Vector3(20.0, 1.3, 20.0), Vector3(-20.0, 0.4, -20.0)],
		"living_sofa": [Vector3(-28.0, 4.0, 2.0), Vector3(-44.0, 8.0, -8.0)],
		"living_parquet": [Vector3(80.0, 1.6, -20.0), Vector3(95.0, 0.2, -35.0)],
	},
}


func _texclose_apply(dev: Node, vp: Viewport) -> void:
	var aa := str(dev.args.get("aa", ""))
	if aa != "":
		vp.use_taa = aa == "taa"
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if aa == "smaa" else (Viewport.SCREEN_SPACE_AA_FXAA if aa == "fxaa" else Viewport.SCREEN_SPACE_AA_DISABLED)
		if aa == "fsr2":
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			vp.scaling_3d_scale = 1.0
	if dev.args.has("aniso"):
		vp.anisotropic_filtering_level = clampi(int(dev.args.aniso), 0, 4) as Viewport.AnisotropicFiltering
	if dev.args.has("mipbias"):
		vp.texture_mipmap_bias = float(dev.args.mipbias)
	dev.log_line("texclose viewport: taa=%s ssaa=%d scaling=%d aniso=%d mipbias=%.2f msaa=%d" % [vp.use_taa, vp.screen_space_aa, vp.scaling_3d_mode, vp.anisotropic_filtering_level, vp.texture_mipmap_bias, vp.msaa_3d])


func _texclose_shot(dev: Node, vp: Viewport, name: String, gpu: bool) -> void:
	await dev.wait(0.7)
	if gpu:
		var acc := 0.0
		for f in 30:
			await RenderingServer.frame_post_draw
			acc += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
		dev.log_line("texclose gpu %-14s %.2f ms" % [name, acc / 30.0])
	await dev.shot("tc_" + name)


## In-process A/B of a viewport setting: per view, GPU ms of setting A and B measured alternately
## (A B A B, 20 frames each) so other GPU load on the machine cancels out. --ab=aniso (4x vs 16x) | aa (TAA vs
## SMAA) | fsr2 (TAA vs FSR2 at native resolution)
func _texclose_ab(dev: Node, vp: Viewport, what: String, name: String) -> void:
	var acc := [0.0, 0.0]
	for rep in 4:
		var b := rep % 2
		match what:
			"aniso":
				vp.anisotropic_filtering_level = (Viewport.ANISOTROPY_16X if b == 1 else Viewport.ANISOTROPY_4X)
			"aa":
				vp.use_taa = b == 0
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if b == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
			"fsr2":
				vp.use_taa = b == 0
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if b == 1 else Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 1.0
		for f in 8:
			await RenderingServer.frame_post_draw
		for f in 20:
			await RenderingServer.frame_post_draw
			acc[b] += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()) / 40.0
	dev.log_line("texclose ab %s %-14s A=%.2f ms B=%.2f ms (B-A %+.2f)" % [what, name, acc[0], acc[1], acc[1] - acc[0]])


func sc_texclose(dev: Node) -> void:
	var only := str(dev.args.get("views", ""))
	var gpu: bool = dev.args.has("gpu")
	var ab := str(dev.args.get("ab", ""))
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "time_limit": 900.0})
	await dev.wait(1.5)
	for v in m.views:
		v.hud.visible = false
	var vp: Viewport = m.views[0].viewport
	_texclose_apply(dev, vp)
	var room := str(dev.args.get("map", "bedroom"))
	if TEXCLOSE_ROOM_VIEWS.has(room):
		if gpu:
			RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
		var rv: Dictionary = TEXCLOSE_ROOM_VIEWS[room]
		for k: String in rv:
			dev.camera_at(0, rv[k][0], rv[k][1])
			await _texclose_shot(dev, vp, k, gpu)
		return
	if ab != "":
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
		for k: String in TEXCLOSE_VIEWS:
			if only != "" and not (k in only.split("+")):
				continue
			dev.camera_at(0, TEXCLOSE_VIEWS[k][0], TEXCLOSE_VIEWS[k][1])
			await dev.wait(0.5)
			await _texclose_ab(dev, vp, ab, k)
		return
	if gpu:
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	for k: String in TEXCLOSE_VIEWS:
		if only != "" and not (k in only.split("+")):
			continue
		dev.camera_at(0, TEXCLOSE_VIEWS[k][0], TEXCLOSE_VIEWS[k][1])
		await _texclose_shot(dev, vp, k, gpu)
	if only != "" and not ("fps" in only.split("+")):
		return
	# first person: the trooper looking across the floor towards the rug, then inside the tank
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	_teleport(p.trooper, Vector3(-34.0, 0.05, -24.0))
	dev.camera_release(0)
	p.camera_fps = true
	rc.set_aim(-2.25, -0.12)
	await _gw(0.6)
	await _texclose_shot(dev, vp, "trooper_fps", gpu)
	p.camera_fps = false
	await _gw(0.4)
	await _texclose_shot(dev, vp, "trooper_tps", gpu)
	await _possess(dev, m, p, rc, "tank")
	p.camera_fps = true
	rc.set_aim(PI, -0.05)
	await _gw(1.0)
	await _texclose_shot(dev, vp, "tank_fps", gpu)


# --- grounding (light branch) ---
# Contact shadows / grounding at toy height. Fixed cameras on every contact case; --tod=afternoon+golden+night;
# per tier: default High, --quality=1, -Low. --gaps logs the measured gap under every prop and pawn.
#   shot.ps1 -Scenario grounding [-Low] [-Extra "--tod=afternoon,--views=desk_legs+crayon,--gaps"]

const GROUND_VIEWS := {
	"desk_legs": [Vector3(10, 2.6, -25), Vector3(15, 1.2, -32.5)],
	"book_stack": [Vector3(-12, 4.0, -4), Vector3(-22, 3.5, -14)],
	"castle": [Vector3(44, 4.0, 46), Vector3(38, 2.0, 38)],
	"chair_legs": [Vector3(19, 2.5, -9), Vector3(25.2, 1.0, -15.2)],
	"chest": [Vector3(-33, 3.2, 29), Vector3(-22, 1.0, 37.5)],
	"blocks": [Vector3(-1, 2.8, -19), Vector3(-8, 2.0, -30)],
	"book_rug": [Vector3(31, 2.2, 12), Vector3(24, 0.6, 4)],
	"crayon": [Vector3(21, 1.6, -11), Vector3(16, 0.3, -18)],
	"ball": [Vector3(31, 2.5, 36), Vector3(22, 3.0, 46)],
	"tank": [Vector3(46, 2.6, 13), Vector3(54, 1.0, 4)],
	"desk_items": [Vector3(29, 31.5, -27), Vector3(40, 28.6, -38)],
	"bed_teddy": [Vector3(-45, 21.5, 30), Vector3(-53, 18.8, 22)],
}


## Toy-height views for any room: up to 5 things on the floor and 5 on raised surfaces (counter, tub rim,
## sofa, table, TV stand...), camera on the room-centre side of each, looking at its base.
func _ground_auto_views(m: Match) -> Dictionary:
	var out := {}
	var floor_items: Array = []
	var raised: Array = []
	for b in m.world_root.get_node("Props").get_children():
		if not (b is Node3D):
			continue
		var lp := _lowest_point(b)
		if is_inf(float(lp[0])):
			continue
		var bottom: float = lp[0]
		(raised if bottom > 4.0 else floor_items).append([b, bottom])
	var pick := func(list: Array, n: int, tag: String) -> void:
		var step := maxi(1, list.size() / n)
		var k := 0
		for i in range(0, list.size(), step):
			if k >= n:
				break
			var b: Node3D = list[i][0]
			var bottom: float = list[i][1]
			var bb := _vis_aabb(b)
			var c := bb.get_center()
			var ext := maxf(bb.size.x, bb.size.z)
			if ext > 60.0:
				continue   # rugs and the like
			var d := Vector3(-c.x, 0, -c.z).normalized()
			if d == Vector3.ZERO:
				d = Vector3(0, 0, 1)
			var dist := clampf(ext * 0.9 + 5.0, 7.0, 32.0)
			var name := "%s_%d_%s" % [tag, k, str(b.get_meta("prop_type", b.name))]
			out[name] = [Vector3(c.x, bottom, c.z) + d * dist + Vector3(0, clampf(ext * 0.18, 1.8, 5.0), 0), Vector3(c.x, bottom + clampf(ext * 0.08, 0.5, 2.5), c.z)]
			k += 1
	pick.call(floor_items, 5, "floor")
	pick.call(raised, 5, "raised")
	return out


func _vis_aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			var a := (c as MeshInstance3D).global_transform * (c as MeshInstance3D).get_aabb()
			out = a if first else out.merge(a)
			first = false
		stack.append_array(c.get_children())
	return out


func _ground_shoot(dev: Node, m: Match, tag: String, views: Array, table := GROUND_VIEWS) -> void:
	for v in m.views:
		v.hud.visible = false
	for k in views:
		if not table.has(k):
			continue
		var c: Array = table[k]
		dev.camera_at(0, c[0], c[1])
		await dev.wait(0.5)
		await dev.shot("ground_%s_%s" % [tag, k])


## Lowest visible vertex of a node's meshes (world space): [y, Vector3 point]. Skips sleep "zZ" labels etc.
func _lowest_point(n: Node) -> Array:
	var best := INF
	var at := Vector3.ZERO
	var stack: Array = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is MeshInstance3D and (c as MeshInstance3D).mesh and (c as MeshInstance3D).is_visible_in_tree() \
				and (c as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			var mi := c as MeshInstance3D
			var xf := mi.global_transform
			for p in mi.mesh.get_faces():
				var w: Vector3 = xf * p
				if w.y < best:
					best = w.y
					at = w
		for ch in c.get_children():
			if not (ch is Pawn) or ch == n:
				stack.append(ch)
	return [best, at]


## Up to ~16 spread vertices of a node's meshes below `max_y` (world space).
func _bottom_points(n: Node, max_y: float) -> Array:
	var pts: Array = []
	var stack: Array = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is MeshInstance3D and (c as MeshInstance3D).mesh and (c as MeshInstance3D).is_visible_in_tree() 				and (c as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			var xf := (c as MeshInstance3D).global_transform
			for p in (c as MeshInstance3D).mesh.get_faces():
				var w: Vector3 = xf * p
				if w.y <= max_y:
					pts.append(w)
		for ch in c.get_children():
			if not (ch is Pawn):
				stack.append(ch)
	var step := maxi(1, pts.size() / 16)
	var out: Array = []
	for i in range(0, pts.size(), step):
		out.append(pts[i])
	return out


func _gap_under(m: Match, n: Node, from: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 0.4, 0), from - Vector3(0, 40, 0), Layers.SOLID | Layers.PROPS)
	var ex: Array[RID] = []
	var stack: Array = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is CollisionObject3D:
			ex.append((c as CollisionObject3D).get_rid())
		stack.append_array(c.get_children())
	q.exclude = ex
	var hit := m.get_world_3d().direct_space_state.intersect_ray(q)
	return from.y - (hit.position as Vector3).y if not hit.is_empty() else -1.0


func _ground_gaps(dev: Node, m: Match) -> void:
	var rows: Array = []
	var bodies: Array = []
	var stack: Array = [m.world_root.get_node("Props")]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is PhysicsBody3D and c != m.world_root.get_node("Props"):
			bodies.append(c)
		else:
			stack.append_array(c.get_children())
	for b in bodies:
		var lp := _lowest_point(b)
		if is_inf(float(lp[0])):
			continue
		# resting = the smallest gap under any of its bottom points (an overhanging corner is not floating)
		var g := INF
		for pt: Vector3 in _bottom_points(b, float(lp[0]) + 0.25):
			var gg := _gap_under(m, b, pt)
			if gg >= 0.0:
				g = minf(g, gg)
		var par: Node = b.get_parent()
		var ty := str(b.get_meta("prop_type", par.get_meta("prop_type", "") if par else ""))
		rows.append([g if not is_inf(g) else -1.0, "%s %s" % [ty if ty != "" else str(b.name), str((lp[1] as Vector3).snapped(Vector3.ONE * 0.1))]])
	for p in m.pawns_root.get_children():
		if p is Pawn:
			var pw := p as Pawn
			var g2 := _gap_under(m, pw, pw.global_position)
			var lp2 := _lowest_point(pw)
			rows.append([g2, "PAWN %s origin y=%.2f lowest mesh y=%.2f (rest pose)" % [pw.kind, pw.global_position.y, float(lp2[0])]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var n_big := 0
	for r in rows:
		if float(r[0]) > 0.15:
			n_big += 1
	dev.log_line("GAPS: %d bodies/pawns checked, %d with a gap > 0.15" % [rows.size(), n_big])
	for r in rows.slice(0, 30):
		dev.log_line("  GAP %.2f  %s" % [r[0], r[1]])


func sc_grounding(dev: Node) -> void:
	var views := _light_list(dev, "views", GROUND_VIEWS.keys() + ["trooper", "jump"])
	for tod in _light_list(dev, "tod", ["afternoon", "golden", "night"]):
		var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "time_of_day": tod, "time_limit": 900.0})
		await dev.wait(2.5)   # props settle
		if dev.args.has("gaps") and tod == _light_list(dev, "tod", ["afternoon", "golden", "night"])[0]:
			_ground_gaps(dev, m)
		var csn := m.world_root.get_node_or_null("ContactShadows")
		if csn and dev.args.has("contactdump"):
			csn.call("dump", dev.shots_dir)

		if str(dev.args.get("map", "bedroom")) != "bedroom":
			var auto := _ground_auto_views(m)
			await _ground_shoot(dev, m, "%s_%s" % [dev.args.map, tod], auto.keys(), auto)
		else:
			await _ground_shoot(dev, m, tod, views)
		if csn:   # steady state (after the views: props have settled into the layer)
			dev.log_line("CONTACT %s: update %.2f ms (every 3rd physics frame), %d live stamps" % [tod, float(csn.get("update_us")) / 1000.0, int(csn.get("stamps_last"))])
		# the trooper standing on the floor, then mid-jump
		var p := m.local_participants()[0]
		var rc: RemoteController = dev.script_controller(p)
		p.trooper.invulnerable_time = 9999.0
		var spot := Vector3(-36, 0.5, -36)
		_teleport(p.trooper, spot)
		await dev.wait(1.0)
		var tp := p.trooper.global_position
		if "trooper" in views:
			dev.camera_at(0, tp + Vector3(3.2, 1.6, 3.2), tp + Vector3(0, 1.0, 0))
			await dev.wait(0.3)
			await dev.shot("ground_%s_trooper" % tod)
		if "jump" in views:
			dev.camera_at(0, tp + Vector3(4.0, 1.4, 4.0), tp + Vector3(0, 1.6, 0))
			rc.state.jump = true
			await dev.wait(0.22)
			rc.state.jump = false
			await dev.shot("ground_%s_jump" % tod)
		dev.camera_release(0)


## Contact check: every prop (and pile member) and every toy must touch what holds it up. Casts a ray
## down under the centre of each body's visual bounds (ignoring the body itself) and reports gaps.
## Wall-hung props are skipped. --rooms=kitchen+... ; physics props are checked as placed (they sleep).
func sc_contact(dev: Node) -> void:
	var rooms: Array = str(dev.args.get("rooms", "kitchen+bathroom+living_room")).split("+", false)
	var hung := ["wall_cabinet", "range_hood", "towel_rail", "wall_shelf", "lamp"]
	for room in rooms:
		var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": room})
		await dev.frames(3)
		var bodies: Array = []
		var props := m.world_root.get_node_or_null("Props")
		for c in props.get_children():
			if c is PhysicsBody3D:
				bodies.append(c)
			for cc in c.get_children():
				if cc is PhysicsProp:
					bodies.append(cc)
		for n in m.get_tree().get_nodes_in_group("toys"):
			bodies.append(n)
		var space := m.get_world_3d().direct_space_state
		var bad := 0
		for body: Node3D in bodies:
			var t := str(body.get_meta("prop_type", (body as Pawn).kind if body is Pawn else body.name))
			if t in hung:
				continue
			var box := AABB()
			var first := true
			for mi in body.find_children("*", "MeshInstance3D", true, false):
				var gi := mi as MeshInstance3D
				if gi.mesh == null or not gi.visible:
					continue
				var a := gi.global_transform * gi.get_aabb()
				box = a if first else box.merge(a)
				first = false
			if first:
				continue
			var exclude: Array[RID] = []
			for pb in [body] + body.find_children("*", "PhysicsBody3D", true, false):
				exclude.append((pb as PhysicsBody3D).get_rid())
			var c := box.get_center()
			var bottom := box.position.y
			if bottom < 0.15:
				continue # on (or sunk into) the floor
			# supported if any of five points under the footprint (centre + inset corners) finds support
			var gap := 99.0
			var hx := box.size.x * 0.3
			var hz := box.size.z * 0.3
			for o in [Vector2.ZERO, Vector2(hx, hz), Vector2(-hx, hz), Vector2(hx, -hz), Vector2(-hx, -hz)]:
				var q := PhysicsRayQueryParameters3D.create(Vector3(c.x + o.x, bottom + 0.6, c.z + o.y), Vector3(c.x + o.x, bottom - 6.0, c.z + o.y), Layers.SOLID)
				q.exclude = exclude
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					gap = minf(gap, bottom - float(hit.position.y))
			if gap > 0.12:
				bad += 1
				dev.log_line("  %s: %s at %s bottom %.2f, support %.2f below (gap %.2f)" % [room, t, str(body.global_position.snapped(Vector3.ONE * 0.1)), bottom, bottom - gap, gap])
		dev.log_line("contact %s: %d bodies checked, %d with a gap > 0.12" % [room, bodies.size(), bad])


# --- sfx ---

## Weapon sound board (bedroom): every weapon fired through its real code path, logging which sound
## played ([sfx] lines: level, unit/max range, distance shelf, priority), then the hearing range per
## sound, near/far at 5/30/80/180 units, a voice-cap stress test and a voice census at the end.
##   powershell -File tools/shot.ps1 -Scenario sfxboard -Timeout 240
func sc_sfxboard(dev: Node) -> void:
	Sfx.log_plays = true
	Sfx.log_sink = func(s: String) -> void: dev.log_line(s)
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "time_limit": 900.0})
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 99999.0
	await _gw(1.0)
	dev.log_line("== hearing range from weapon power: unit_size (full level) / max_distance (silent) ==")
	for nm in ["step", "rifle_trooper", "robot_laser", "pillow_launch", "pirate_flintlock", "rocket_launch", "tank_mg", "plane_gun", "tank_cannon"]:
		var pf := Sfx.profile(nm)
		var rg := Sfx.range_for(float(pf.power))
		dev.log_line("  %-17s power %6.1f -> unit %5.1f, max %5.0f, level %+.1f dB" % [nm, float(pf.power), rg.x, rg.y, float(pf.db)])
	for e in [["explo_rocket", 3.5], ["explo_grenade", 5.5], ["explo_shell", 6.5], ["explo_bomb", 7.0], ["explo_wreck", 7.2]]:
		var pw: float = 1.1 * pow(float(e[1]), 3.0)
		var rg2 := Sfx.range_for(pw)
		dev.log_line("  %-17s r %.1f -> power %5.0f, unit %5.1f, max %5.0f" % [e[0], float(e[1]), pw, rg2.x, rg2.y])
	dev.log_line("== near / far (what AudioStreamPlayer3D does): heard dB, distance shelf, reverb minus dry ==")
	for nm in ["rifle_trooper", "tank_mg", "tank_cannon", "explo_bomb", "step"]:
		var row := []
		for d in [5.0, 30.0, 80.0, 180.0]:
			var x := Sfx.describe(nm, d, 0.0, 377.0 if nm == "explo_bomb" else -1.0)
			row.append("%3.0fu: %6.1f dB, shelf %5.1f dB@%.0f, wet-dry %+5.1f" % [d, float(x.dry_db), float(x.shelf_db), float(x.shelf_hz), float(x.wet_minus_dry)])
		dev.log_line("  %-14s %s" % [nm, " | ".join(row)])
	if not dev.args.has("quick"):   # --quick: tables + recordings only
		await _sfx_tour(dev, m, p, rc)
	dev.log_line("== same rifle shot / big blast heard at 5 / 30 / 80 / 180 / 270 units ==")
	var ears := Sfx.listeners()
	if not ears.is_empty():
		var ear: Vector3 = ears[0]
		for d in [5.0, 30.0, 80.0, 180.0, 270.0]:
			Sfx.play_at("rifle_trooper", ear + Vector3(d, 0.0, 0.0), 0.0, -1.0, -1.0, false)
			await _gw(0.05)
			Sfx.play_at("explo_bomb", ear + Vector3(0.0, 0.0, d), 0.0, -1.0, -1.0, false, 377.0)
			await _gw(0.05)
	await _gw(1.0)
	dev.log_line("== voice cap stress: 60 requests in one frame ==")
	Sfx.log_plays = false
	var names := ["imp_wood", "imp_tile", "step", "rifle_trooper", "tank_mg", "explo_grenade", "explo_bomb", "hit"]
	for i in 60:
		Sfx._last.clear()   # bypass the same-name throttle to really stress the cap
		Sfx.play_at(names[i % names.size()], Vector3(randf_range(-50, 50), 2.0, randf_range(-40, 40)), 0.0, -1.0, -1.0, false)
	Sfx._prune()
	var counts := {}
	for v in Sfx._voices:
		var k: String = (v as Node).get_meta("sfx_name", "?")
		counts[k] = int(counts.get(k, 0)) + 1
	dev.log_line("  live voices %d (cap %d): %s" % [Sfx._voices.size(), Sfx.MAX_ACTIVE, counts])
	await _gw(4.0)
	Sfx._prune()
	dev.log_line("  live voices after 4 s: %d, cached sound names: %d" % [Sfx._voices.size(), Sfx._streams.size()])
	if dev.args.has("record"):
		# what the SFX bus really outputs: a 3D MG burst 25 u away, with and without reverb decimation
		Sfx.log_plays = false
		await _sfx_record(dev, "tank_mg", 0.09, true)
		await _sfx_record(dev, "tank_mg", 0.09, false)
		await _sfx_record(dev, "rifle_trooper", 0.11, true)
		await _sfx_record(dev, "rifle_trooper", 0.11, false)
	Sfx.log_sink = Callable()
	dev.log_line("sfxboard done")


## Records the SFX bus (post limiter, room reverb included) while `nm` fires every `interval` s from the
## middle of the room; `tidy` = reverb decimation + tail ducking on (the game's setting) or both off.
func _sfx_record(dev: Node, nm: String, interval: float, tidy: bool) -> void:
	var ears := Sfx.listeners()
	var bi := AudioServer.get_bus_index("SFX")
	if ears.is_empty() or bi < 0:
		return
	Sfx.wet_decimation = tidy
	Sfx.tail_ducking = tidy
	var src := Vector3(0, 3, 0) if ears[0].distance_to(Vector3(0, 3, 0)) > 12.0 else ears[0] + Vector3(14.0, 0.0, 10.0)
	var rec := AudioEffectRecord.new()
	AudioServer.add_bus_effect(bi, rec)
	var idx := AudioServer.get_bus_effect_count(bi) - 1
	await _gw(0.3)
	rec.set_recording_active(true)
	for i in int(1.6 / interval):
		Sfx._last.clear()
		Sfx.play_at(nm, src, 0.0, -1.0, -1.0, false)
		await _gw(interval)
	await _gw(2.0)
	rec.set_recording_active(false)
	var wav := rec.get_recording()
	var file := "rec_%s_%s.wav" % [nm, "tidy" if tidy else "plain"]
	if wav:
		wav.save_to_wav(dev.shots_dir.path_join(file))
	dev.log_line("recorded %s (%s), source %.0f u away" % [file, "ok" if wav else "no audio", src.distance_to(ears[0])])
	AudioServer.remove_bus_effect(bi, idx)
	Sfx.wet_decimation = true
	Sfx.tail_ducking = true


## Every weapon through its real code path: the trooper (burst, reload, grenade), then each toy's fire
## and alt fire, then a toy wreck.
func _sfx_tour(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	dev.log_line("== trooper ==")
	rc.set_aim(0.0, -0.05)
	rc.state.fire = true
	await _gw(0.5)
	rc.state.fire = false
	rc.state.reload = true
	await _gw(0.15)
	rc.state.reload = false
	await _gw(1.7)
	rc.state.alt_fire = true
	await _gw(0.1)
	rc.state.alt_fire = false
	await _gw(3.0)
	for kind in ["tank", "plane", "racer", "robot", "pirate", "teddy", "doll", "ninja", "knight", "dino", "monkey"]:
		if _toy(m, kind) == null:
			dev.log_line("== %s: not in this map" % kind)
			continue
		dev.log_line("== %s ==" % kind)
		var toy := await _possess(dev, m, p, rc, kind)
		rc.state.possess = false
		rc.set_aim(toy.rotation.y if toy else 0.0, -0.08)
		rc.state.fire = true
		await _gw(3.8 if kind == "robot" else 0.7)   # the robot holds the trigger until it overheats
		rc.state.fire = false
		await _gw(0.9)
		rc.state.alt_fire = true
		await _gw(0.4)
		rc.state.alt_fire = false
		await _gw(2.4 if kind == "plane" else 1.4)   # the bomb has to land
		rc.state.possess = true
		await _gw(0.6)
		rc.state.possess = false
		await _gw(0.4)
	dev.log_line("== toy wreck ==")
	var victim := _toy(m, "racer", 1)
	if victim:
		victim.take_damage(99999.0, -1)
		await _gw(4.0)


## Online sound check (client side of tools/nettest.ps1 -Scenario sfxnet -Port 24707): the server's
## weapon sounds arrive with their power/owner, our own rifle comes back as our 2D "own weapon" sound.
func sc_sfxnet(dev: Node) -> void:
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
	var counts := {}
	var own := {}
	Sfx.log_plays = true
	Sfx.log_sink = func(s: String) -> void:
		var parts := s.split(" ")
		if parts.size() > 1:
			var k := parts[1]
			if s.contains("own weapon"):
				own[k] = int(own.get(k, 0)) + 1
			else:
				counts[k] = int(counts.get(k, 0)) + 1
	await dev.wait(2.0)
	var p := m.get_participant(Net.my_pid)
	var rc: RemoteController = dev.script_controller(p)
	rc.state.fire = true
	await dev.wait(1.0)
	rc.state.fire = false
	await dev.wait(12.0)
	Sfx.log_plays = false
	Sfx.log_sink = Callable()
	dev.log_line("sounds heard from the server: %s" % counts)
	dev.log_line("own weapon (2D): %s" % own)
	var weapons := 0
	for k in counts:
		if str(k).begins_with("rifle_") or str(k).begins_with("tank_") or str(k).begins_with("explo_") or str(k).begins_with("imp_") or str(k) in ["plane_gun", "robot_laser", "pirate_flintlock", "rocket_launch", "pillow_launch"]:
			weapons += int(counts[k])
	dev.log_line("%s: %d replicated weapon/impact sounds, own rifle %d" % ["PASS" if weapons > 0 and int(own.get("rifle_trooper", 0)) > 0 else "FAIL", weapons, int(own.get("rifle_trooper", 0))])


# --- music ---
# Music director checks (music branch). Every decision is logged as "[music] ...", states as "MUSIC <tag> | ...".
#   shot.ps1 -Scenario music -Timeout 300                 menus, jukebox, loop wrap, one match per room, night
#   shot.ps1 -Scenario music -Extra "--map=kitchen"        one room only
#   shot.ps1 -Scenario music -Extra "--balance=30"         + a bots fight: Music vs SFX bus levels for 30 s
#   shot.ps1 -Scenario music -Extra "--balance=40,--only=balance"   just the level check

func _mlog(dev: Node, tag: String) -> void:
	dev.log_line("MUSIC %s | %s" % [tag, Game.music.status()])


func _mcheck(dev: Node, what: String, ok: bool) -> void:
	dev.log_line("%s: %s" % ["PASS" if ok else "FAIL", what])


func sc_music(dev: Node) -> void:
	var mu := Game.music
	mu.log_events = true
	mu.hold_scale = 0.15
	var maps: Array = [str(dev.args.map)] if dev.args.has("map") else MapLibrary.BUILTIN
	if str(dev.args.get("only", "")) != "balance":
		# --- menus: main theme, lobby on the setup screen, back home resumes, credits, jukebox
		get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
		await dev.wait(2.5)
		_mlog(dev, "menu")
		_mcheck(dev, "menu plays the main theme", mu.track_id == "menu_main")
		var menu := get_tree().current_scene
		menu.call("_open_setup", 1, "")
		await dev.wait(2.5)
		_mlog(dev, "setup")
		_mcheck(dev, "setup screen plays the lobby loop", MusicDirector.meta(mu.track_id).get("role", "") == "lobby")
		menu.call("pop")
		await dev.wait(2.5)
		_mlog(dev, "home again")
		menu.call("_open_credits")
		await dev.wait(1.5)
		_mlog(dev, "credits")
		menu.call("_open_jukebox")
		await dev.wait(0.8)
		mu.jukebox_play("bedroom_a_intense")
		await dev.wait(1.2)
		await dev.shot("music_jukebox")
		_mlog(dev, "jukebox")
		# loop wrap: jump near the loop end, the bed must come back at loop_start (Godot beat-count loop)
		for id in ["menu_main", "bedroom_a_intense", "kitchen_a_calm"]:
			var t := MusicDirector.meta(id)
			if t.is_empty():
				continue
			mu.jukebox_play(id)
			await dev.wait(1.0)
			mu._cur().seek(float(t.loop_end) - 1.5)
			await dev.wait(3.0)
			var pos := mu._cur().get_playback_position()
			var want := float(t.loop_start) + 1.5
			_mcheck(dev, "loop wrap %s: pos %.2f, expected about %.2f (loop %.2f-%.2f)" % [id, pos, want, t.loop_start, t.loop_end], absf(pos - want) < 0.6)
		mu.jukebox_play("sting_victory")
		await dev.wait(0.5)
		_mlog(dev, "jukebox sting")
		menu.call("pop")
		await dev.wait(1.0)
		_mlog(dev, "back to credits")
		_mcheck(dev, "jukebox closed", mu.context == "credits")
		# --- matches: the right set per room theme, intensity up/down, stingers, pause, final minute, results
		var first := true
		for mp in maps:
			var m: Match = await dev.start_match({"mode": "ctf" if first else "tdm", "bots": 0, "map": mp, "time_limit": 300.0, "time_of_day": "afternoon"})
			await dev.wait(4.5)
			var theme := MapBuilder.theme_of(m.map_data.get("room", {}))
			_mlog(dev, "match %s (theme %s)" % [mp, theme])
			var tm := MusicDirector.meta(mu.track_id)
			_mcheck(dev, "room %s plays its own set: %s" % [mp, mu.track_id], tm.get("theme", "") == theme and tm.get("role", "") == "match" and int(tm.get("intensity", -1)) == 0)
			if first:
				mu.forced_intensity = 1.0
				await dev.wait(4.5)
				_mlog(dev, "forced intense")
				_mcheck(dev, "intense track after the bar-synced crossfade", int(MusicDirector.meta(mu.track_id).get("intensity", 0)) == 1)
				mu.sting("lead")
				await dev.wait(0.8)
				_mlog(dev, "sting lead")
				m.toggle_pause()
				await dev.wait(1.0)
				_mlog(dev, "paused")
				await dev.shot("music_paused")
				_mcheck(dev, "pause low-pass engaged", mu._lp != null and mu._lp.cutoff_hz < 1500.0)
				m.toggle_pause()
				await dev.wait(1.0)
				_mlog(dev, "resumed")
				mu.forced_intensity = 0.0
				await dev.wait(9.0)
				_mlog(dev, "forced calm")
				_mcheck(dev, "back to calm on a phrase", int(MusicDirector.meta(mu.track_id).get("intensity", 1)) == 0)
				mu.forced_intensity = -1.0
				m.time_left = 58.0
				await dev.wait(3.0)
				_mlog(dev, "final minute")
				_mcheck(dev, "final minute plays a hurry cue", mu.hurry and MusicDirector.meta(mu.track_id).get("role", "") == "hurry")
				m.end_match()
				await dev.wait(9.0)
				_mlog(dev, "results")
				await dev.shot("music_results")
				_mcheck(dev, "results loop after the end sting", MusicDirector.meta(mu.track_id).get("role", "") == "results")
			first = false
		var mn: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": maps[0], "time_of_day": "night", "time_limit": 300.0})
		await dev.wait(4.5)
		_mlog(dev, "night")
		_mcheck(dev, "night plays a night set: %s" % mu.track_id, bool(MusicDirector.meta(mu.track_id).get("night", false)) or MusicDirector.ids_where("match", "", 1).is_empty())
	# --- balance: Music vs SFX bus peaks in a bots fight
	var bal := float(dev.args.get("balance", "0"))
	if bal > 0.0:
		var mb: Match = await dev.start_match({"mode": "tdm", "bots": 9, "bot_skill": 0.6, "map": maps[0], "time_limit": bal + 120.0, "score_limit": 99999})
		var me := mb.local_participants()[0]
		var rcb: RemoteController = dev.script_controller(me)
		me.trooper.invulnerable_time = 99999.0
		await dev.wait(3.0)
		# real combat drives the intensity: the local trooper joins a bot and keeps firing
		mu.hold_scale = 1.0
		for p in mb.participants:
			if p.is_bot and p.team != me.team and p.pawn:
				_teleport(me.trooper, p.pawn.global_position + Vector3(3, 0.5, 0))
				break
		rcb.state.fire = true
		var t_up := -1.0
		for i in 24:
			await dev.wait(0.5)
			if mu.state == 1 and t_up < 0.0:
				t_up = i * 0.5
		rcb.state.fire = false
		_mlog(dev, "local combat")
		_mcheck(dev, "firing next to enemies raises the music to the battle track (after %.1f s)" % t_up, mu.state == 1)
		# listen from inside the fight: the camera (and the 3D listener) follows a bot in third person
		var follow: Participant = null
		for p in mb.participants:
			if p.is_bot and p.pawn:
				follow = p
				break
		if follow:
			mb.views[0].rig.participant = follow
			dev.camera_release(0)
		var mi := AudioServer.get_bus_index("Music")
		var si := AudioServer.get_bus_index("SFX")
		var mus: Array = []
		var sfx: Array = []
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < bal * 1000.0:
			await get_tree().process_frame
			mus.append(maxf(AudioServer.get_bus_peak_volume_left_db(mi, 0), AudioServer.get_bus_peak_volume_right_db(mi, 0)))
			sfx.append(maxf(AudioServer.get_bus_peak_volume_left_db(si, 0), AudioServer.get_bus_peak_volume_right_db(si, 0)))
		var stats := func(a: Array) -> String:
			var v := a.filter(func(x: float) -> bool: return x > -90.0)
			v.sort()
			if v.is_empty():
				return "silent"
			return "p10 %.1f  p50 %.1f  p90 %.1f  max %.1f dB  (%d%% of frames audible)" % [v[int(v.size() * 0.1)], v[int(v.size() * 0.5)], v[int(v.size() * 0.9)], v[-1], 100 * v.size() / maxi(a.size(), 1)]
		dev.log_line("BALANCE (listener follows %s, music state %s) music: %s" % [follow.name if follow else "-", ["calm", "intense"][mu.state], stats.call(mus)])
		dev.log_line("BALANCE sfx:   %s" % stats.call(sfx))
		_mlog(dev, "balance end")
	dev.log_line("music memory: %s" % dev.fmt_snapshot(dev.snapshot()))
	mu.log_events = false
	mu.hold_scale = 1.0


# --- video ---
## Gameplay capture to share (~40 s). The local player is driven by the bot AI, so the real HUD, camera
## and audio are recorded. Record with Godot's Movie Maker (fixed frame rate, audio included):
##   shot.ps1 -Scenario video -Resolution 1920x1080 -Timeout 150 -Engine "--write-movie C:/nospace/raw.avi --fixed-fps 30" -Extra "--map=living_room"
## Options: --dur=40 --fps=30 --mode=tdm --n=9 --tod=afternoon --map=<room>.
## Logs "VIDEO_START frame=N" so the match loading can be trimmed off with ffmpeg (-ss N/fps).
func sc_video(dev: Node) -> void:
	var fps := int(dev.args.get("fps", "30"))
	var dur := float(dev.args.get("dur", "40"))
	var m: Match = await dev.start_match({"mode": str(dev.args.get("mode", "tdm")), "bots": int(dev.args.get("n", "9")),
		"bot_skill": 0.7, "time_of_day": str(dev.args.get("tod", "afternoon"))})
	var me := m.local_participants()[0]
	me.bot_skill = 0.85
	var bc := m.make_bot_controller(me)
	m.controllers_root.add_child(bc)
	me.controller = bc
	me.camera_fps = false
	var rs: Vector3 = m.info.get("size", Vector3(144, 92, 112))
	dev.log_line("VIDEO_START frame=%d fps=%d room=%s" % [Engine.get_frames_drawn(), fps, str(m.map_data.get("name", "?"))])
	# 1) opening: a slow, low dolly across the room while everyone spawns and runs for the toys
	var open_frames := int(4.5 * fps)
	var a := Vector3(-rs.x * 0.40, rs.y * 0.42, rs.z * 0.42)
	var b := Vector3(-rs.x * 0.05, rs.y * 0.20, rs.z * 0.30)
	var look_a := Vector3(rs.x * 0.05, 2.0, -rs.z * 0.10)
	var look_b := Vector3(rs.x * 0.10, 4.0, -rs.z * 0.25)
	for i in open_frames:
		var t := smoothstep(0.0, 1.0, float(i) / float(open_frames))
		dev.camera_at(0, a.lerp(b, t), look_a.lerp(look_b, t))
		await dev.frames(1)
	dev.camera_release(0)
	# 2) gameplay: third person, a stretch in first person, back to third person
	var rest := maxf(dur - 4.5, 6.0)
	var segs := [[false, rest * 0.45], [true, rest * 0.25], [false, rest * 0.30]]
	for s in segs:
		me.camera_fps = bool(s[0])
		await dev.frames(int(float(s[1]) * fps))
	dev.log_line("VIDEO_END frame=%d  %s | %s" % [Engine.get_frames_drawn(), m.mode.hud_text(me), m.mode.status_text(me)])

# --- story ---
# Story-mode scenarios live in src/dev/story_scenarios.gd (story lane).

## Vehicle radio (docs/RADIO.md): shot.ps1 -Scenario radio -Headless -Extra "--radio_audio"
func sc_radio(dev: Node) -> void:
	var rs: Node = load("res://src/dev/radio_scenarios.gd").new()
	add_child(rs)
	await rs.run(dev)


func sc_story_ch1(dev: Node) -> void:
	await load("res://src/dev/story_scenarios.gd").new().ch1(dev)


func sc_story_ui(dev: Node) -> void:
	await load("res://src/dev/story_scenarios.gd").new().ui(dev)


func sc_story_smoke(dev: Node) -> void:
	await load("res://src/dev/story_scenarios.gd").new().smoke(dev)


func sc_story_finds(dev: Node) -> void:
	await load("res://src/dev/story_scenarios.gd").new().finds(dev)


func sc_story_race(dev: Node) -> void:
	await load("res://src/dev/story_scenarios.gd").new().race(dev)


## The world dump the static story checker reads (tools/story/reach_check.py, docs/STORY_CONTRACTS.md).
## Headless only: tools/shot.ps1 -Scenario story_reach -Headless -Timeout 600
func sc_story_reach(dev: Node) -> void:
	await load("res://src/dev/story_scenarios.gd").new().reach(dev)
# --- interact ---
# Household objects (docs/INTERACTION.md). shot.ps1 -Scenario interact [-Extra "--only=fridge+tv"] [-Low]
#   fridge, tv, book, tap, toaster, drawer: each section opens / uses its object through the real request
#   path (Interact.request from the local participant), with prompt + highlight shots at toy level.

func _ix_aim(rc: RemoteController, pawn: Pawn, at: Vector3) -> void:
	var from = pawn.global_position + Vector3.UP * 1.55
	var d = (at - from).normalized()
	rc.set_aim(atan2(-d.x, -d.z), asin(clampf(d.y, -1.0, 1.0)))


func _ix_place(dev: Node, p: Participant, rc: RemoteController, pos: Vector3, look: Vector3) -> void:
	_teleport(p.pawn, pos)
	_ix_aim(rc, p.pawn, look)
	await dev.wait(0.15)
	_teleport(p.pawn, pos)


func _ix_check(dev: Node, what: String, ok: bool) -> void:
	dev.log_line("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		dev.exit_code = 3


func _ix_use(dev: Node, p: Participant, id: String, verb := "") -> void:
	var n = Interact.find(id)
	if n == null:
		_ix_check(dev, "%s exists" % id, false)
		return
	Interact.request(p, id, verb if verb != "" else n.primary_verb())
	await dev.wait(0.05)


func sc_interact(dev: Node) -> void:
	var only = str(dev.args.get("only", "fridge+tv+book+tap+toaster+drawer"))
	Interact.interacted.connect(func(id: String, verb: String, actor: Node) -> void:
		dev.log_line("interacted %s %s by %s" % [id, verb, actor.name if actor else "-"]))
	Interact.item_revealed.connect(func(cid: String, item: String) -> void: dev.log_line("item_revealed %s %s" % [cid, item]))
	if only.contains("fridge") or only.contains("tap") or only.contains("toaster") or only.contains("drawer"):
		var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "kitchen", "interactables": true,
			"time_of_day": str(dev.args.get("tod", "afternoon"))})
		var p = m.local_participants()[0]
		var rc: RemoteController = dev.script_controller(p)
		p.trooper.invulnerable_time = 9999.0
		dev.log_line("kitchen ids: %s" % [Interact.live_ids()])
		if only.contains("fridge"):
			await _ix_fridge(dev, m, p, rc)
		if only.contains("tap"):
			await _ix_tap(dev, m, p, rc)
		if only.contains("toaster"):
			await _ix_toaster(dev, m, p, rc)
		if only.contains("drawer"):
			await _ix_drawer(dev, m, p, rc)
	if only.contains("tv") or only.contains("book"):
		var m2: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "living_room", "interactables": true,
			"time_of_day": str(dev.args.get("tod", "afternoon"))})
		var p2 = m2.local_participants()[0]
		var rc2: RemoteController = dev.script_controller(p2)
		p2.trooper.invulnerable_time = 9999.0
		dev.log_line("living room ids: %s" % [Interact.live_ids()])
		if only.contains("tv"):
			await _ix_tv(dev, m2, p2, rc2)
		if only.contains("book"):
			await _ix_book(dev, m2, p2, rc2)
	dev.log_line("interact done")


func _ix_fridge(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var f = Interact.find("kitchen.fridge")
	_ix_check(dev, "kitchen.fridge registered", f != null)
	if f == null:
		return
	Interact.set_contents("kitchen.fridge", "gear")
	var fp = f.focus_global()
	await _ix_place(dev, p, rc, Vector3(fp.x + 1.5, 0.3, fp.z + 4.0), fp)
	await dev.wait(0.4)
	var t = Interact.target_for(p)
	_ix_check(dev, "fridge targeted from the floor (got %s)" % (t.id if t else "none"), t == f)
	await dev.shot("fridge_prompt")
	# one button, one prompt: the possess hint (a tank is in reach) must not also claim E / the object's pad button
	var dev0 = p.device
	p.device = HumanController.DEVICE_ANY
	Settings.last_input_pad = true
	Settings.input_device_changed.emit(true)
	await dev.wait(0.3)
	await dev.shot("fridge_prompt_pad")
	Settings.last_input_pad = false
	Settings.input_device_changed.emit(false)
	p.device = dev0
	await dev.wait(0.2)
	await _ix_use(dev, p, "kitchen.fridge")
	await dev.wait(0.25)
	await dev.shot("fridge_opening")
	await dev.wait(1.2)
	_ix_check(dev, "fridge open", bool(Interact.get_state("kitchen.fridge").get("open", false)))
	await dev.shot("fridge_open_player")
	var base = f.global_position
	dev.camera_at(0, base + Vector3(10, 9, 30), base + Vector3(0, 22, 0))
	await dev.wait(0.3)
	await dev.shot("fridge_open_wide")
	dev.camera_at(0, base + Vector3(3, 14, 18), base + Vector3(-1, 18, -2))
	await dev.wait(0.3)
	await dev.shot("fridge_inside_close")
	dev.camera_at(0, base + Vector3(14, 6, 40), base + Vector3(-12, 16, 14))
	await dev.wait(0.3)
	await dev.shot("fridge_door_bins")
	dev.camera_at(0, base + Vector3(4, 2.2, 22), base + Vector3(0, 6, 8))
	await dev.wait(0.3)
	await dev.shot("fridge_toy_level")
	dev.camera_release(0)
	# stand on the middle shelf (walkable), take the item
	await _ix_place(dev, p, rc, base + Vector3(0, 22.4, 2.0), f.item_anchor.global_position)
	await dev.wait(0.6)
	dev.log_line("trooper on shelf at y=%.1f (shelf top 21.4)" % (p.pawn.global_position.y - base.y))
	_ix_check(dev, "stands on the fridge shelf", absf(p.pawn.global_position.y - base.y - 21.4) < 0.8)
	t = Interact.target_for(p)
	dev.log_line("target on shelf: %s" % (t.id if t else "none"))
	await dev.shot("fridge_shelf_item")
	if t and t.id == "kitchen.fridge.item":
		await _ix_use(dev, p, t.id)
	await dev.wait(0.3)
	_ix_check(dev, "item collected", Interact.get_contents("kitchen.fridge") == "" and bool(Interact.get_state("kitchen.fridge.item").get("collected", false)))
	# close it
	var cf = f.focus_global()
	await _ix_place(dev, p, rc, Vector3(cf.x + 3.0, 0.3, cf.z + 3.0), cf)
	await dev.wait(0.3)
	await _ix_use(dev, p, "kitchen.fridge")
	await dev.wait(1.0)
	_ix_check(dev, "fridge closed", not bool(Interact.get_state("kitchen.fridge").get("open", true)))
	dev.camera_at(0, base + Vector3(10, 9, 30), base + Vector3(0, 22, 0))
	await dev.wait(0.2)
	await dev.shot("fridge_closed")
	dev.camera_release(0)


func _ix_tap(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var t = Interact.find("kitchen.tap")
	_ix_check(dev, "kitchen.tap registered", t != null)
	if t == null:
		return
	var knob = t.focus_global()
	await _ix_place(dev, p, rc, knob + Vector3(5.0, -1.0, -0.6), knob)
	await dev.wait(0.4)
	var tg = Interact.target_for(p)
	_ix_check(dev, "tap targeted from behind the sink (got %s)" % (tg.id if tg else "none"), tg == t)
	await dev.shot("tap_prompt")
	await _ix_use(dev, p, "kitchen.tap")
	await dev.wait(0.6)
	_ix_check(dev, "tap on", bool(Interact.get_state("kitchen.tap").get("on", false)))
	var sink = t.global_transform * t.basin_center
	dev.camera_at(0, sink + Vector3(9, 6, 12), sink + Vector3(0, 3, -2))
	await dev.wait(0.3)
	await dev.shot("tap_running")
	# the funny bit: stand under the jet
	var sp = t.global_transform * t.spout
	_teleport(p.pawn, Vector3(sp.x, sink.y + 0.3, sp.z))
	await dev.wait(0.5)
	dev.log_line("trooper under the jet moved to %s (spout %s)" % [str(p.pawn.global_position.snapped(Vector3.ONE * 0.1)), str(sp.snapped(Vector3.ONE * 0.1))])
	await dev.wait(5.0)
	dev.camera_at(0, sink + Vector3(9, 6, 12), sink + Vector3(0, 3, -2))
	await dev.wait(0.2)
	await dev.shot("tap_basin_full")
	dev.camera_at(0, sink + Vector3(3, 1.8, 9), sink + Vector3(0, 2.5, -3))
	await dev.wait(0.2)
	await dev.shot("tap_toy_level")
	dev.camera_release(0)
	await _ix_place(dev, p, rc, knob + Vector3(5.0, -1.0, -0.6), knob)
	await dev.wait(0.3)
	await _ix_use(dev, p, "kitchen.tap")
	await dev.wait(2.0)
	_ix_check(dev, "tap off", not bool(Interact.get_state("kitchen.tap").get("on", true)))
	dev.camera_at(0, sink + Vector3(9, 6, 12), sink + Vector3(0, 3, -2))
	await dev.wait(0.2)
	await dev.shot("tap_draining")
	dev.camera_release(0)


func _ix_toaster(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var t = Interact.find("kitchen.toaster")
	_ix_check(dev, "kitchen.toaster registered", t != null)
	if t == null:
		return
	var lv = t.focus_global()
	await _ix_place(dev, p, rc, Vector3(lv.x + 3.2, t.global_position.y + 0.3, lv.z + 3.5), lv)
	await dev.wait(0.4)
	var tg = Interact.target_for(p)
	_ix_check(dev, "toaster targeted (got %s)" % (tg.id if tg else "none"), tg == t)
	await dev.shot("toaster_prompt")
	await _ix_use(dev, p, "kitchen.toaster")
	await dev.wait(0.5)
	var c = t.global_position
	dev.camera_at(0, c + Vector3(6, 6, 11), c + Vector3(0, 4, 0))
	await dev.wait(0.2)
	await dev.shot("toaster_down_glow")
	# hop on top for the launch
	_teleport(p.pawn, c + Vector3(0, 6.6, 0))
	var y0 = p.pawn.global_position.y
	var peak = y0
	var tt = 0.0
	var shot_done = false
	while tt < 5.0:
		await dev.wait(0.05)
		tt += 0.05
		peak = maxf(peak, p.pawn.global_position.y)
		if not shot_done and p.pawn.global_position.y > y0 + 8.0:
			shot_done = true
			dev.camera_at(0, c + Vector3(14, 10, 24), c + Vector3(-4, 14, 0))
			await dev.shot("toaster_pop_launch")
	dev.camera_release(0)
	dev.log_line("toaster launch: peak %.1f units above the toaster top (y0 %.1f), landed at %s" % [peak - y0, y0, str(p.pawn.global_position.snapped(Vector3.ONE * 0.1))])
	_ix_check(dev, "toaster popped (pops=%d)" % int(Interact.get_state("kitchen.toaster").get("pops", 0)), int(Interact.get_state("kitchen.toaster").get("pops", 0)) >= 1)
	_ix_check(dev, "toaster launched the trooper high (%.1f)" % (peak - y0), peak - y0 > 25.0)


func _ix_drawer(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var d = Interact.find("kitchen.drawer_3")
	_ix_check(dev, "kitchen.drawer_3 registered", d != null)
	if d == null:
		return
	Interact.set_contents("kitchen.drawer_3", "battery")
	var f = d.focus_global()
	await _ix_place(dev, p, rc, Vector3(f.x + 2.0, 33.3, f.z - 1.8), f)
	await dev.wait(0.4)
	var tg = Interact.target_for(p)
	_ix_check(dev, "drawer targeted from the worktop (got %s)" % (tg.id if tg else "none"), tg == d)
	await dev.shot("drawer_prompt")
	await _ix_use(dev, p, "kitchen.drawer_3")
	await dev.wait(0.8)
	_ix_check(dev, "drawer open", bool(Interact.get_state("kitchen.drawer_3").get("open", false)))
	var c = d.box.global_position
	dev.camera_at(0, c + Vector3(7, 9, 10), c + Vector3(0, -1, -3))
	await dev.wait(0.2)
	await dev.shot("drawer_open")
	dev.camera_at(0, c + Vector3(-4, 1.2, 9), c + Vector3(2, -0.5, -2))
	await dev.wait(0.2)
	await dev.shot("drawer_toy_level")
	# step into it, then shut it: the spring flings the trooper out
	_teleport(p.pawn, c + Vector3(-4.0, -1.2, -1.0))
	await dev.wait(0.6)
	dev.log_line("trooper in drawer at %s" % str(p.pawn.global_position.snapped(Vector3.ONE * 0.1)))
	Interact.server_try(p.pawn, "kitchen.drawer_3", "close")
	var y0 = p.pawn.global_position.y
	var peak = y0
	for i in 20:
		await dev.wait(0.05)
		peak = maxf(peak, p.pawn.global_position.y)
	_ix_check(dev, "drawer closed", not bool(Interact.get_state("kitchen.drawer_3").get("open", true)))
	_ix_check(dev, "closing the drawer flung the trooper (%.1f up)" % (peak - y0), peak - y0 > 3.0)
	dev.camera_release(0)


func _ix_tv(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var tv = Interact.find("living_room.tv")
	_ix_check(dev, "living_room.tv registered", tv != null)
	_ix_check(dev, "remote buttons registered", Interact.find("living_room.remote_power") != null and Interact.find("living_room.remote_ch_up") != null)
	if tv == null:
		return
	var scr = tv.global_position
	var front = tv.global_basis.z
	# the TV's own power button, from the top of the TV stand
	var btn = tv.focus_global()
	var stand = btn + front * 3.5
	stand.y = scr.y - 18.6
	await _ix_place(dev, p, rc, stand, btn)
	await dev.wait(0.4)
	var tg = Interact.target_for(p)
	_ix_check(dev, "TV power button targeted from the stand (got %s)" % (tg.id if tg else "none"), tg == tv)
	await dev.shot("tv_prompt")
	await _ix_use(dev, p, "living_room.tv")
	await dev.wait(1.0)
	_ix_check(dev, "TV on", bool(Interact.get_state("living_room.tv").get("on", false)))
	var cam = scr + front * 34.0 + Vector3(0, -12, 0)
	dev.camera_at(0, cam, scr)
	await dev.wait(0.5)
	await dev.shot("tv_ch1")
	# the remote on the coffee table: press its buttons (aimed), then jump on one
	var pw = Interact.find("living_room.remote_power")
	var up = Interact.find("living_room.remote_ch_up")
	var vol = Interact.find("living_room.remote_vol")
	var rpos = up.global_position
	await _ix_place(dev, p, rc, rpos + Vector3(2.6, 0.2, 2.6), up.focus_global())
	await dev.wait(0.4)
	tg = Interact.target_for(p)
	dev.log_line("remote target: %s" % (tg.id if tg else "none"))
	await dev.shot("remote_prompt")
	dev.camera_at(0, rpos + Vector3(5, 3.5, 6), rpos + Vector3(0, 0.5, 0))
	await dev.wait(0.2)
	await dev.shot("remote_close")
	dev.camera_release(0)
	for ch in [2, 3, 4]:
		await _ix_use(dev, p, "living_room.remote_ch_up", "press")
		await dev.wait(0.7)
		_ix_check(dev, "channel %d" % ch, int(Interact.get_state("living_room.tv").get("channel", 0)) == ch)
		dev.camera_at(0, cam, scr)
		await dev.wait(0.35)
		await dev.shot("tv_ch%d" % ch)
		dev.camera_release(0)
		await dev.wait(0.1)
	_ix_check(dev, "remote state records presses", int(Interact.get_state("living_room.remote").get("presses", 0)) >= 3)
	for k in 2:
		await _ix_use(dev, p, "living_room.remote_vol", "press")
		await dev.wait(0.3)
	_ix_check(dev, "volume 3 (max)", int(Interact.get_state("living_room.tv").get("volume", 0)) == 3)
	# physical: jump onto the power button -> the TV goes off
	var pb = pw.focus_global()
	_teleport(p.pawn, pb + Vector3(0, 4.0, 0))
	await dev.wait(1.2)
	dev.log_line("after the jump: trooper at %s, power button presses %s, tv %s" % [str(p.pawn.global_position.snapped(Vector3.ONE * 0.1)), str(Interact.get_state("living_room.remote_power")), str(Interact.get_state("living_room.tv"))])
	_ix_check(dev, "landing on the power button turned the TV off", not bool(Interact.get_state("living_room.tv").get("on", true)))
	dev.camera_at(0, cam, scr)
	await dev.wait(0.6)
	await dev.shot("tv_off")
	dev.camera_release(0)
	# lock: the story can lock the remote
	Interact.set_locked("living_room.remote", true, "Needs a heavy toy")
	await _ix_place(dev, p, rc, rpos + Vector3(2.6, 0.2, 2.6), pw.focus_global())
	await dev.wait(0.4)
	await dev.shot("remote_locked_prompt")
	await _ix_use(dev, p, "living_room.remote_power", "press")
	await dev.wait(0.3)
	_ix_check(dev, "locked remote refuses", not bool(Interact.get_state("living_room.tv").get("on", true)))
	Interact.set_locked("living_room.remote", false)
	# leave it on for the rest (book shots get the TV glow)
	await _ix_use(dev, p, "living_room.remote_power", "press")
	await dev.wait(0.3)


func _ix_book(dev: Node, m: Match, p: Participant, rc: RemoteController) -> void:
	var bk = Interact.find("living_room.book_3")
	_ix_check(dev, "living_room.book_3 registered", bk != null)
	if bk == null:
		return
	dev.log_line("book_3 contents: '%s'" % Interact.get_contents("living_room.book_3"))
	var fp = bk.focus_global()
	var out = -(bk.book.global_basis * bk.book.frame.basis).x
	await _ix_place(dev, p, rc, Vector3(fp.x + out.x * 5.0, 0.3, fp.z + out.z * 5.0), fp)
	await dev.wait(0.4)
	var tg = Interact.target_for(p)
	_ix_check(dev, "book targeted in the shelf (got %s)" % (tg.id if tg else "none"), tg == bk)
	await dev.shot("book_prompt")
	dev.camera_at(0, fp + out * 14.0 + Vector3(4, 3, 0), fp)
	await dev.wait(0.2)
	await dev.shot("book_shelf")
	dev.camera_release(0)
	# pull from the side (a falling book lands where you stand)
	var side = out.cross(Vector3.UP).normalized()
	await _ix_place(dev, p, rc, Vector3(fp.x + out.x * 3.0 - side.x * 4.0, 0.3, fp.z + out.z * 3.0 - side.z * 4.0), fp)
	await _ix_use(dev, p, "living_room.book_3")
	await dev.wait(0.35)
	dev.camera_at(0, fp + out * 14.0 + Vector3(4, 3, 0), fp)
	await dev.shot("book_falling")
	await dev.wait(2.0)
	dev.camera_release(0)
	var lying = bk.focus_global()
	dev.log_line("book pulled out: now at %s (was %s)" % [str(lying.snapped(Vector3.ONE * 0.1)), str(fp.snapped(Vector3.ONE * 0.1))])
	_ix_check(dev, "book left the shelf", lying.distance_to(fp) > 3.0)
	await _ix_place(dev, p, rc, Vector3(lying.x + out.x * 4.5, 0.3, lying.z + out.z * 4.5), lying)
	await dev.wait(0.4)
	tg = Interact.target_for(p)
	_ix_check(dev, "fallen book targeted (got %s, verb %s)" % [tg.id if tg else "none", tg.primary_verb() if tg else "-"], tg == bk)
	await dev.shot("book_open_prompt")
	await _ix_use(dev, p, "living_room.book_3")
	await dev.wait(0.5)
	var c = bk.focus_global()
	dev.camera_at(0, c + out * 7.0 + Vector3(0, 5, 0), c)
	await dev.shot("book_opening")
	await dev.wait(1.2)
	_ix_check(dev, "book open", bool(Interact.get_state("living_room.book_3").get("open", false)))
	c = bk.focus_global()
	dev.camera_at(0, c + out * 7.0 + Vector3(0, 5, 0), c)
	await dev.wait(0.2)
	await dev.shot("book_open_item")
	dev.camera_at(0, c + out * 10.0 + Vector3(3, 2.0, 0), c)
	await dev.wait(0.2)
	await dev.shot("book_open_toy_level")
	dev.camera_release(0)
	var item = Interact.find("living_room.book_3.item")
	_ix_check(dev, "the hidden photo shows", item != null)
	if item:
		await _ix_place(dev, p, rc, Vector3(c.x + out.x * 3.5, 0.3, c.z + out.z * 3.5), item.focus_global())
		await dev.wait(0.4)
		tg = Interact.target_for(p)
		dev.log_line("item target: %s" % (tg.id if tg else "none"))
		await dev.shot("book_item_prompt")
		await _ix_use(dev, p, "living_room.book_3.item")
		await dev.wait(0.3)
		_ix_check(dev, "photo collected", Interact.get_contents("living_room.book_3") == "")
	# an empty book: dust and a moth
	var b2 = Interact.find("living_room.book_5")
	if b2:
		var f2 = b2.focus_global()
		var sd = out.cross(Vector3.UP).normalized()
		await _ix_place(dev, p, rc, Vector3(f2.x + out.x * 3.0 - sd.x * 4.0, 0.3, f2.z + out.z * 3.0 - sd.z * 4.0), f2)
		await _ix_use(dev, p, "living_room.book_5")
		await dev.wait(2.2)
		var l2 = b2.focus_global()
		await _ix_place(dev, p, rc, Vector3(l2.x + out.x * 4.5, 0.3, l2.z + out.z * 4.5), l2)
		dev.log_line("book_5 before open: state %s at %s" % [str(Interact.get_state("living_room.book_5")), str(b2.book.global_position.snapped(Vector3.ONE * 0.1))])
		await _ix_use(dev, p, "living_room.book_5")
		await dev.wait(0.7)
		dev.log_line("book_5 after open: state %s at %s frozen %s" % [str(Interact.get_state("living_room.book_5")).left(60), str(b2.book.global_position.snapped(Vector3.ONE * 0.1)), b2.book.freeze])
		dev.camera_at(0, l2 + out * 8.0 + Vector3(2, 5, 0), l2 + Vector3(0, 3, 0))
		await dev.wait(0.1)
		await dev.shot("book_empty_moth")
		dev.camera_release(0)
	# export / import round trip (story saves)
	var saved = Interact.export_state()
	Interact.set_state("living_room.book_3", {"open": false})
	await dev.wait(0.6)
	Interact.import_state(saved)
	await dev.wait(0.3)
	_ix_check(dev, "export/import restores the open book", bool(Interact.get_state("living_room.book_3").get("open", false)))


# Online: host (window) + client (window), both see the fridge the client opens and the tap the host
# turns on. Run with tools/nettest_interact.ps1 (port 24708).
func sc_ixhost(dev: Node) -> void:
	var port = int(dev.args.get("port", "24708"))
	var cfg = {"mode": "tdm", "bots": 2, "map": "kitchen", "interactables": true, "stay_after_end": true, "time_limit": 900.0,
		"locals": [{"name": "Host", "device": -1}]}
	if not Net.host(cfg, port):
		_ix_check(dev, "host on port %d (%s)" % [port, Net.last_error], false)
		return
	var t = 0.0
	while (Game.match_node == null or not Game.match_node.is_node_ready()) and t < 20.0:
		await dev.wait(0.25)
		t += 0.25
	var m = Game.match_node
	await dev.wait(1.0)
	var me = m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(me)
	me.trooper.invulnerable_time = 9999.0
	var opened_by = []
	Interact.interacted.connect(func(id: String, verb: String, actor: Node) -> void:
		opened_by.append([id, verb, actor])
		dev.log_line("interacted %s %s by %s" % [id, verb, (actor as Pawn).participant.name if actor and (actor as Pawn).participant else "-"]))
	var f = Interact.find("kitchen.fridge")
	var tap = Interact.find("kitchen.tap")
	# wait for a client
	var client: Participant = null
	t = 0.0
	while client == null and t < 45.0:
		await dev.wait(0.5)
		t += 0.5
		for q in m.participants:
			if not q.is_bot and q != me:
				client = q
	_ix_check(dev, "a client joined", client != null)
	if client == null:
		return
	while client.pawn == null and t < 60.0:
		await dev.wait(0.25)
		t += 0.25
	client.pawn.invulnerable_time = 9999.0
	# put the client's soldier at the fridge door (server authority), the host by the sink
	var fp = f.focus_global()
	_teleport(client.pawn, Vector3(fp.x + 1.5, 0.3, fp.z + 4.0))
	var knob = tap.focus_global()
	await _ix_place(dev, me, rc, knob + Vector3(5.0, -1.0, -0.6), knob)
	dev.log_line("client %s placed at the fridge" % client.name)
	t = 0.0
	while not bool(Interact.get_state("kitchen.fridge").get("open", false)) and t < 30.0:
		await dev.wait(0.25)
		t += 0.25
		if client.pawn and client.pawn.global_position.distance_to(Vector3(fp.x + 1.5, 0.3, fp.z + 4.0)) > 3.0:
			_teleport(client.pawn, Vector3(fp.x + 1.5, 0.3, fp.z + 4.0))
	var by_client = opened_by.any(func(e: Array) -> bool: return e[0] == "kitchen.fridge" and e[1] == "open" and (e[2] as Pawn).participant == client)
	_ix_check(dev, "host: the client opened the fridge (server-validated request)", by_client)
	await dev.wait(1.0)
	var base = f.global_position
	dev.camera_at(0, base + Vector3(10, 9, 30), base + Vector3(0, 22, 0))
	await dev.wait(0.3)
	await dev.shot("host_fridge_open")
	dev.camera_release(0)
	# the host turns on the tap: the client must see it
	await _ix_use(dev, me, "kitchen.tap")
	await dev.wait(0.5)
	_ix_check(dev, "host: tap on", bool(Interact.get_state("kitchen.tap").get("on", false)))
	# milestone C: the host shuts the kitchen curtains (the client's room must go dark)
	await dev.wait(2.0)
	Interact.set_state("kitchen.curtains", {"open": false})
	# a refused request: the client asks for the toaster from across the room (out of reach)
	await dev.wait(12.0)
	_ix_check(dev, "host: far-away toaster request refused", int(Interact.get_state("kitchen.toaster").get("pops", 0)) == 0 and not bool(Interact.get_state("kitchen.toaster").get("down", false)))
	dev.log_line("host done")


func sc_ixclient(dev: Node) -> void:
	var port = int(dev.args.get("port", "24708"))
	await dev.wait(float(dev.args.get("delay", "6")))
	Net.join("127.0.0.1", port)
	var t = 0.0
	while t < 30.0 and (Game.match_node == null or Game.match_node.views.is_empty()):
		await dev.wait(0.25)
		t += 0.25
	var m = Game.match_node
	if m == null or m.views.is_empty():
		_ix_check(dev, "joined the host (%s)" % Net.last_error, false)
		return
	dev.log_line("joined after %.1fs as pid %d" % [t, Net.my_pid])
	var p = m.get_participant(Net.my_pid)
	var f = Interact.find("kitchen.fridge")
	_ix_check(dev, "client: objects on (mode enabled from the server)", Interact.is_mode_enabled() and f != null)
	if f == null:
		return
	# wait for the server to bring us to the fridge
	var fp = f.focus_global()
	t = 0.0
	while t < 30.0 and (p.pawn == null or p.pawn.global_position.distance_to(fp) > 7.5):
		await dev.wait(0.25)
		t += 0.25
	dev.log_line("at the fridge after %.1fs (pawn %s)" % [t, str(p.pawn.global_position.snapped(Vector3.ONE * 0.1)) if p.pawn else "-"])
	# a request the server must refuse first: the toaster across the room
	Interact.request(p, "kitchen.toaster", "push")
	await dev.wait(0.6)
	_ix_check(dev, "client: far toaster stays up", not bool(Interact.get_state("kitchen.toaster").get("down", false)))
	Interact.request(p, "kitchen.fridge", "open")
	t = 0.0
	while t < 5.0 and not bool(Interact.get_state("kitchen.fridge").get("open", false)):
		await dev.wait(0.1)
		t += 0.1
	_ix_check(dev, "client: fridge open replicated (%.1fs)" % t, bool(Interact.get_state("kitchen.fridge").get("open", false)))
	await dev.wait(1.0)
	_ix_check(dev, "client: the door swung open locally (%.2f rad)" % f.door.rotation.y, f.door.rotation.y < -1.5)
	var base = f.global_position
	dev.camera_at(0, base + Vector3(10, 9, 30), base + Vector3(0, 22, 0))
	await dev.wait(0.3)
	await dev.shot("client_fridge_open")
	t = 0.0
	while t < 10.0 and not bool(Interact.get_state("kitchen.tap").get("on", false)):
		await dev.wait(0.2)
		t += 0.2
	_ix_check(dev, "client: sees the host's tap running", bool(Interact.get_state("kitchen.tap").get("on", false)))
	var tap = Interact.find("kitchen.tap")
	await dev.wait(3.0)
	var sink = tap.global_transform * tap.basin_center
	dev.camera_at(0, sink + Vector3(9, 6, 12), sink + Vector3(0, 3, -2))
	await dev.wait(0.3)
	await dev.shot("client_tap_running")
	# milestone C: left running, the tap overflows into a puddle (replicated state, local puddle node)
	t = 0.0
	while t < 12.0 and not bool(Interact.get_state("kitchen.tap").get("puddle", false)):
		await dev.wait(0.25)
		t += 0.25
	var pud = tap.get_node_or_null("Puddle")
	_ix_check(dev, "client: the overflow puddle appears (%.1fs)" % t, pud != null and bool(Interact.get_state("kitchen.tap").get("puddle", false)))
	# the host shut the curtains: no sun here either
	t = 0.0
	while t < 12.0 and bool(Interact.get_state("kitchen.curtains").get("open", true)):
		await dev.wait(0.25)
		t += 0.25
	await dev.wait(0.5)
	var sun = m.world_root.find_child("Sun", true, false)
	_ix_check(dev, "client: curtains shut by the host cut the sun", sun != null and not sun.visible)
	dev.camera_at(0, Vector3(50, 40, 50), Vector3(-20, 10, -20))
	await dev.wait(0.4)
	await dev.shot("client_dark")
	dev.camera_release(0)
	dev.log_line("client done")


func sc_story_side(dev: Node) -> void:
	await load("res://src/dev/story_scenarios.gd").new().side(dev)


func sc_story_medals(dev: Node) -> void:
	await load("res://src/dev/story_scenarios.gd").new().medals(dev)


# --- house ---
# The connected apartment (house lane, docs/HOUSE.md):
#   shot.ps1 -Scenario apartment [-Low] [-Extra "--tod=night"]       walkthrough of every room and doorway:
#        screenshots, streaming log, room load times (worst frame), frame-time spikes, memory per stop
#   shot.ps1 -Scenario house_budget [-Low] [-Extra "--at=living_room"]   budget check with a room + its neighbours
#   shot.ps1 -Scenario house_diff -Headless                            the four rooms' shells vs main's builder
#   shot.ps1 -Scenario navcheck -Extra "--rooms=apartment"             paths between every room

func _house() -> Node:
	var n: Node = get_node_or_null("HouseScenarios")
	if n == null:
		n = load("res://src/dev/house_scenarios.gd").new()
		n.name = "HouseScenarios"
		n.set("sc", self)
		add_child(n)
	return n


func sc_apartment(dev: Node) -> void:
	await _house().sc_apartment(dev)


func sc_story_retain(dev: Node) -> void:
	await _house().sc_story_retain(dev)


func sc_script_mem(dev: Node) -> void:
	await _house().sc_script_mem(dev)


func sc_house_cold(dev: Node) -> void:
	await _house().sc_house_cold(dev)


func sc_house_c4dark(dev: Node) -> void:
	await _house().sc_house_c4dark(dev)


func sc_house_budget(dev: Node) -> void:
	await _house().sc_house_budget(dev)


func sc_house_diff(dev: Node) -> void:
	await _house().sc_house_diff(dev)


func sc_house_prof(dev: Node) -> void:
	await _house().sc_house_prof(dev)


func sc_house_interact(dev: Node) -> void:
	await _house().sc_house_interact(dev)


func sc_house_objects(dev: Node) -> void:
	await _house().sc_house_objects(dev)


func sc_house_story_budget(dev: Node) -> void:
	await _house().sc_house_story_budget(dev)


func sc_house_passages(dev: Node) -> void:
	await _house().sc_house_passages(dev)


func sc_house_hall(dev: Node) -> void:
	await _house().sc_house_hall(dev)


func sc_house_rematch(dev: Node) -> void:
	await _house().sc_house_rematch(dev)


func sc_house_circle(dev: Node) -> void:
	await _house().sc_house_circle(dev)


func sc_house_cycle(dev: Node) -> void:
	await _house().sc_house_cycle(dev)


func sc_house_bake(dev: Node) -> void:
	await _house().sc_house_bake(dev)


func sc_rig_bake(dev: Node) -> void:
	await _house().sc_rig_bake(dev)

# --- interact milestone B: every room, every object (shot.ps1 -Scenario interactb [-Extra "--rooms=bedroom+kitchen"]) ---
# Drives each object through Interact.server_try with the trooper (or a heavy toy) standing next to it, checks
# the state change, and shoots a close view at toy level.

func _ixb_cam(dev: Node, n, name: String, dist := 14.0, up := 5.0) -> void:
	var f: Vector3 = n.focus_global()
	# candidate directions: the prop's front (props face +Z), turned a bit either way, toward the room middle
	var fronts: Array = []
	var par = n.get_parent()
	if par is Node3D:
		var z: Vector3 = (par as Node3D).global_basis.z
		z.y = 0.0
		if z.length() > 0.1:
			fronts.append(z.normalized())
	var c: Vector3 = Game.match_node.world_root.global_position
	var tc := Vector3(c.x - f.x, 0.0, c.z - f.z)
	if tc.length() > 0.1:
		fronts.append(tc.normalized())
	if fronts.is_empty():
		fronts.append(Vector3(0, 0, 1))
	var cands: Array = []
	for fw in fronts:
		for a in [0.35, -0.35, 0.0, 0.8, -0.8]:
			cands.append((fw as Vector3).rotated(Vector3.UP, a))
	# keep the one with the clearest line of sight (furniture in between pushes the camera closer)
	var space := Game.match_node.get_world_3d().direct_space_state
	var best_pos := f + (cands[0] as Vector3) * dist + Vector3.UP * up
	var best_d := -1.0 # (all blocked: the first candidate at full distance)
	for d in cands:
		var want: Vector3 = f + (d as Vector3) * dist + Vector3.UP * up
		# from a little way out (the object's own parts and the shelf it sits on don't count)
		var q := PhysicsRayQueryParameters3D.create(f + (d as Vector3) * 3.0 + Vector3.UP * 1.5, want)
		q.collision_mask = Layers.SOLID | Layers.PAWNS | Layers.DEBRIS
		var hit := space.intersect_ray(q)
		var free: float = dist if hit.is_empty() else (hit.position - f).length() - 2.0
		if free < 6.0:
			continue
		if free > best_d + 0.5:
			best_d = free
			best_pos = f + ((want - f).normalized()) * maxf(free, 4.0)
		if free >= dist - 0.1:
			break
	dev.log_line("cam %s: free %.1f of %.1f" % [name, best_d, dist])
	dev.camera_at(0, best_pos, f)
	await dev.wait(0.35)
	await dev.shot(name)


func _ixb_try(dev: Node, p, id: String, verb := "", who = null) -> bool:
	var n = Interact.find(id)
	if n == null:
		_ix_check(dev, "%s exists" % id, false)
		return false
	var actor = who if who != null else p.pawn
	var v: String = verb if verb != "" else n.primary_verb()
	Interact.dev_ignore_range = true
	var ok: bool = Interact.server_try(actor, id, v)
	Interact.dev_ignore_range = false
	dev.log_line("%s %s -> %s  state %s" % [id, v, ok, str(Interact.get_state(id)).left(90)])
	return ok


func sc_interactb(dev: Node) -> void:
	var rooms: Array = str(dev.args.get("rooms", "bedroom+kitchen+bathroom+living_room")).split("+", false)
	for room in rooms:
		var m = await dev.start_match({"mode": "tdm", "bots": 0, "map": room, "interactables": true,
			"time_of_day": str(dev.args.get("tod", "afternoon"))})
		var p = m.local_participants()[0]
		dev.script_controller(p)
		p.trooper.invulnerable_time = 9999.0
		await dev.wait(0.5)
		dev.log_line("%s ids (%d): %s" % [room, Interact.live_ids().size(), Interact.live_ids()])
		match room:
			"bedroom": await _ixb_bedroom(dev, m, p)
			"kitchen": await _ixb_kitchen(dev, m, p)
			"bathroom": await _ixb_bathroom(dev, m, p)
			"living_room": await _ixb_living(dev, m, p)
	dev.log_line("interactb done")


func _ixb_bedroom(dev: Node, m, p) -> void:
	var ids := ["bedroom.toy_chest", "bedroom.drawer_1", "bedroom.drawer_2", "bedroom.walkie_talkie", "bedroom.desk_lamp", "bedroom.light_switch", "bedroom.night_light", "bedroom.clock", "bedroom.book_1"]
	for id in ids:
		_ix_check(dev, "%s registered" % id, Interact.find(id) != null)
	await _ixb_cam(dev, Interact.find("bedroom.toy_chest"), "bed_chest_closed", 30.0, 12.0)
	_ix_check(dev, "toy chest refuses the trooper (heavy lid)", not await _ixb_try(dev, p, "bedroom.toy_chest", "open"))
	var teddy = _toy(m, "teddy")
	Interact.set_contents("bedroom.toy_chest", "button_eye")
	_ix_check(dev, "a teddy lifts the toy chest lid", await _ixb_try(dev, p, "bedroom.toy_chest", "open", teddy))
	await dev.wait(1.0)
	await _ixb_cam(dev, Interact.find("bedroom.toy_chest"), "bed_chest_open", 30.0, 16.0)
	Interact.set_contents("bedroom.drawer_1", "sticker:1")
	await _ixb_try(dev, p, "bedroom.drawer_1", "open")
	await dev.wait(0.8)
	await _ixb_cam(dev, Interact.find("bedroom.drawer_1"), "bed_desk_drawer", 16.0, 8.0)
	await _ixb_cam(dev, Interact.find("bedroom.walkie_talkie"), "bed_walkie", 8.0, 3.0)
	_ix_check(dev, "walkie picked up", await _ixb_try(dev, p, "bedroom.walkie_talkie"))
	await _ixb_try(dev, p, "bedroom.desk_lamp")
	await dev.wait(0.3)
	await _ixb_cam(dev, Interact.find("bedroom.desk_lamp"), "bed_lamp_off", 20.0, 8.0)
	await _ixb_try(dev, p, "bedroom.desk_lamp")
	await _ixb_cam(dev, Interact.find("bedroom.light_switch"), "bed_switch", 14.0, 6.0)
	_ix_check(dev, "light switch toggles", await _ixb_try(dev, p, "bedroom.light_switch"))
	await dev.wait(0.3)
	dev.camera_at(0, Vector3(40, 40, 40), Vector3(-20, 10, -20))
	await dev.wait(0.3)
	await dev.shot("bed_light_toggled")
	await _ixb_try(dev, p, "bedroom.clock")
	await dev.wait(0.2)
	await _ixb_cam(dev, Interact.find("bedroom.clock"), "bed_clock", 14.0, 5.0)
	Interact.set_contents("bedroom.book_2", "gear:1")
	await _ixb_try(dev, p, "bedroom.book_2", "pull")
	await dev.wait(1.5)
	await _ixb_try(dev, p, "bedroom.book_2", "open")
	await dev.wait(1.4)
	await _ixb_cam(dev, Interact.find("bedroom.book_2"), "bed_book_open", 12.0, 7.0)
	# milestone C: curtains + light switch = a dark room
	_ix_check(dev, "bedroom.curtains registered", Interact.find("bedroom.curtains") != null)
	var cf: Vector3 = Interact.find("bedroom.curtains").focus_global()
	cf.x = float(Interact.find("bedroom.curtains").win_x)
	dev.camera_at(0, Vector3(cf.x - 10.0, 30.0, cf.z + 75.0), Vector3(cf.x, 34.0, cf.z))
	await dev.wait(0.3)
	await dev.shot("bed_curtains_open")
	_ix_check(dev, "curtains close", await _ixb_try(dev, p, "bedroom.curtains") and not bool(Interact.get_state("bedroom.curtains").get("open", true)))
	await dev.wait(1.0)
	var sun = m.world_root.find_child("Sun", true, false)
	_ix_check(dev, "curtains shut cut the sun", sun == null or not sun.visible)
	dev.camera_at(0, Vector3(cf.x - 10.0, 30.0, cf.z + 75.0), Vector3(cf.x, 34.0, cf.z))
	await dev.wait(0.3)
	await dev.shot("bed_curtains_shut")
	if bool(Interact.get_state("bedroom.light_switch").get("on", false)):
		await _ixb_try(dev, p, "bedroom.light_switch")
	if bool(Interact.get_state("bedroom.desk_lamp").get("on", false)):
		await _ixb_try(dev, p, "bedroom.desk_lamp")
	await dev.wait(3.0)
	dev.camera_at(0, Vector3(40, 40, 40), Vector3(-20, 10, -20))
	await dev.wait(0.3)
	var cn = Interact.find("bedroom.curtains")
	dev.log_line("curtains state %s cloth0 %s vis %s" % [Interact.get_state("bedroom.curtains"), cn.cloths[0].transform.origin, cn.cloths[0].is_visible_in_tree()])
	await dev.shot("bed_dark")
	await _ixb_try(dev, p, "bedroom.curtains")
	await dev.wait(0.9)
	_ix_check(dev, "curtains open again: sun back", sun == null or sun.visible)
	dev.camera_release(0)


func _ixb_kitchen(dev: Node, m, p) -> void:
	for id in ["kitchen.freezer", "kitchen.microwave", "kitchen.microwave_dial", "kitchen.oven", "kitchen.oven_light", "kitchen.kettle", "kitchen.radio", "kitchen.cupboard_2", "kitchen.light_switch"]:
		_ix_check(dev, "%s registered" % id, Interact.find(id) != null)
	await _ixb_try(dev, p, "kitchen.freezer", "open")
	await dev.wait(0.8)
	await _ixb_cam(dev, Interact.find("kitchen.freezer"), "kit_freezer", 22.0, 4.0)
	Interact.set_contents("kitchen.microwave", "gear:2")
	await _ixb_try(dev, p, "kitchen.microwave", "open")
	await dev.wait(0.8)
	await _ixb_cam(dev, Interact.find("kitchen.microwave"), "kit_microwave_open", 16.0, 4.0)
	await _ixb_try(dev, p, "kitchen.microwave", "close")
	await dev.wait(0.5)
	_ix_check(dev, "microwave runs", await _ixb_try(dev, p, "kitchen.microwave_dial", "use") and bool(Interact.get_state("kitchen.microwave").get("running", false)))
	await dev.wait(1.0)
	await _ixb_cam(dev, Interact.find("kitchen.microwave"), "kit_microwave_running", 16.0, 4.0)
	await dev.wait(6.0)
	_ix_check(dev, "microwave dinged (stopped)", not bool(Interact.get_state("kitchen.microwave").get("running", true)))
	await _ixb_try(dev, p, "kitchen.oven", "open")
	await _ixb_try(dev, p, "kitchen.oven_light", "toggle")
	await dev.wait(0.8)
	_ix_check(dev, "oven light on kitchen.oven", bool(Interact.get_state("kitchen.oven").get("light", false)))
	await _ixb_cam(dev, Interact.find("kitchen.oven"), "kit_oven", 22.0, 6.0)
	await _ixb_try(dev, p, "kitchen.kettle")
	await dev.wait(1.5)
	await _ixb_cam(dev, Interact.find("kitchen.kettle"), "kit_kettle", 14.0, 5.0)
	await _ixb_try(dev, p, "kitchen.radio")
	await _ixb_cam(dev, Interact.find("kitchen.radio"), "kit_radio", 16.0, 5.0)
	await _ixb_try(dev, p, "kitchen.cupboard_2", "open")
	await dev.wait(0.7)
	await _ixb_cam(dev, Interact.find("kitchen.cupboard_2"), "kit_cupboard", 22.0, 4.0)
	dev.camera_release(0)


func _ixb_bathroom(dev: Node, m, p) -> void:
	for id in ["bathroom.tap_bath", "bathroom.plug", "bathroom.toilet", "bathroom.washing_machine", "bathroom.washing_machine_dial", "bathroom.tap_sink", "bathroom.mirror_cabinet", "bathroom.light_switch"]:
		_ix_check(dev, "%s registered" % id, Interact.find(id) != null)
	Interact.set_state("bathroom.tap_bath", {"water": 0.0})
	await dev.wait(0.6)
	await _ixb_cam(dev, Interact.find("bathroom.tap_bath"), "bath_empty", 40.0, 22.0)
	await _ixb_try(dev, p, "bathroom.tap_bath", "toggle")
	await dev.wait(6.0)
	var w := float(Interact.get_state("bathroom.tap_bath").get("water", 0.0))
	_ix_check(dev, "bath fills (water %.2f)" % w, w > 0.2)
	await _ixb_cam(dev, Interact.find("bathroom.tap_bath"), "bath_filling", 40.0, 22.0)
	await _ixb_try(dev, p, "bathroom.tap_bath", "toggle")
	await _ixb_try(dev, p, "bathroom.plug", "pull")
	await dev.wait(3.0)
	var w2 := float(Interact.get_state("bathroom.tap_bath").get("water", 1.0))
	_ix_check(dev, "plug drains (water %.2f < %.2f)" % [w2, w], w2 < w)
	_ix_check(dev, "toilet flushes", await _ixb_try(dev, p, "bathroom.toilet"))
	await dev.wait(0.3)
	await _ixb_cam(dev, Interact.find("bathroom.toilet"), "bath_toilet", 26.0, 10.0)
	_ix_check(dev, "toilet lid lifts", await _ixb_try(dev, p, "bathroom.toilet_lid", "open"))
	await dev.wait(0.7)
	await _ixb_try(dev, p, "bathroom.toilet")
	await dev.wait(0.3)
	await _ixb_cam(dev, Interact.find("bathroom.toilet_lid"), "bath_toilet_lid", 24.0, 12.0)
	_ix_check(dev, "toilet roll unrolls", await _ixb_try(dev, p, "bathroom.toilet_roll", "pull"))
	await dev.wait(0.9)
	await _ixb_cam(dev, Interact.find("bathroom.toilet_roll"), "bath_toilet_roll", 16.0, 2.0)
	var wm = Interact.find("bathroom.washing_machine")
	var blocked := 0
	if wm:
		var inv: Transform3D = wm.get_parent().global_transform.affine_inverse()
		for sp in m.info.get("spawns", []):
			var lp: Vector3 = inv * (sp.xform as Transform3D).origin
			if absf(lp.x) < 11.0 and absf(lp.z) < 11.0:
				blocked += 1
	_ix_check(dev, "no spawn under the washing machine (%d)" % blocked, blocked == 0)
	await _ixb_try(dev, p, "bathroom.washing_machine", "open")
	await dev.wait(0.8)
	await _ixb_cam(dev, Interact.find("bathroom.washing_machine"), "bath_washer_open", 26.0, 6.0)
	await _ixb_try(dev, p, "bathroom.washing_machine", "close")
	await dev.wait(0.5)
	_ix_check(dev, "washer runs", await _ixb_try(dev, p, "bathroom.washing_machine_dial", "use"))
	await _ixb_try(dev, p, "bathroom.tap_sink")
	await _ixb_try(dev, p, "bathroom.mirror_cabinet", "open")
	await dev.wait(0.8)
	await _ixb_cam(dev, Interact.find("bathroom.mirror_cabinet"), "bath_cabinet", 24.0, 2.0)
	dev.camera_release(0)


func _ixb_living(dev: Node, m, p) -> void:
	for id in ["living_room.piano_key_1", "living_room.piano_key_8", "living_room.piano_bench", "living_room.lamp", "living_room.fireplace", "living_room.clock", "living_room.radio", "living_room.light_switch"] + (["living_room.book_40"] if Settings.quality >= 1 else []):
		_ix_check(dev, "%s registered" % id, Interact.find(id) != null)
	var notes := []
	Interact.interacted.connect(func(id: String, verb: String, _a: Node) -> void:
		if id == "living_room.piano":
			notes.append(verb))
	for k in [1, 3, 5, 3, 1]:
		await _ixb_try(dev, p, "living_room.piano_key_%d" % k)
		await dev.wait(0.3)
	_ix_check(dev, "piano relays every key (%d)" % notes.size(), notes.size() == 5)
	await _ixb_cam(dev, Interact.find("living_room.piano_key_4"), "liv_piano", 26.0, 10.0)
	Interact.set_contents("living_room.piano_bench", "letter")
	await _ixb_try(dev, p, "living_room.piano_bench", "open")
	await dev.wait(1.0)
	await _ixb_cam(dev, Interact.find("living_room.piano_bench"), "liv_bench", 26.0, 14.0)
	await _ixb_try(dev, p, "living_room.fireplace")
	await _ixb_try(dev, p, "living_room.lamp")
	await dev.wait(0.5)
	await _ixb_cam(dev, Interact.find("living_room.fireplace"), "liv_fire_out", 50.0, 14.0)
	await _ixb_try(dev, p, "living_room.fireplace")
	await dev.wait(0.6)
	await _ixb_cam(dev, Interact.find("living_room.fireplace"), "liv_fire_lit", 50.0, 14.0)
	await _ixb_try(dev, p, "living_room.radio")
	await _ixb_try(dev, p, "living_room.clock")
	var upper := "living_room.book_40" if Settings.quality >= 1 else "living_room.book_12" # Low: only the bottom shelf is real
	await _ixb_try(dev, p, upper, "pull")
	await dev.wait(1.3)
	await _ixb_cam(dev, Interact.find(upper), "liv_upper_book", 20.0, 8.0)
	dev.camera_release(0)


# --- interact milestone C: versus fun with objects on (shot.ps1 -Scenario ixversus) ---
# Kitchen: toaster launch pad along the aim, tap overflow puddle + skid, kettle whistle / microwave ding
# (loud), light switch + curtains dark; living room: TV full volume masks footsteps.

func sc_ixversus(dev: Node) -> void:
	var m = await dev.start_match({"mode": "tdm", "bots": 0, "map": "kitchen", "interactables": true})
	var p = m.local_participants()[0]
	var rc = dev.script_controller(p)
	p.trooper.invulnerable_time = 9999.0
	await dev.wait(0.5)
	_ix_check(dev, "versus flag", Interact.is_versus())
	# toaster launch pad: stand on it looking +X, push the lever, fly along +X
	var ts = Interact.find("kitchen.toaster")
	var top: Vector3 = ts.global_transform * Vector3(0, 8.4, 0)
	p.trooper.global_position = top
	p.trooper.velocity = Vector3.ZERO
	rc.set_aim(-PI * 0.5, 0.0) # looking toward +X
	await dev.wait(0.4)
	var x0: float = p.trooper.global_position.x
	await _ixb_try(dev, p, "kitchen.toaster", "push")
	await dev.wait(3.6)
	_ix_check(dev, "toaster launches along the aim (dx %.1f)" % (p.trooper.global_position.x - x0), p.trooper.global_position.x - x0 > 8.0)
	await dev.wait(2.0)
	# tap overflow: a puddle in front of the sink after ~7 s, a runner skids
	await _ixb_try(dev, p, "kitchen.tap", "toggle")
	await dev.wait(8.0)
	_ix_check(dev, "tap overflows into a puddle", bool(Interact.get_state("kitchen.tap").get("puddle", false)))
	var tap = Interact.find("kitchen.tap")
	var pud = tap.get_node_or_null("Puddle")
	_ix_check(dev, "puddle node", pud != null)
	if pud:
		await dev.wait(2.6)
		dev.camera_at(0, pud.global_position + Vector3(0, 24, 30), pud.global_position)
		await dev.wait(0.3)
		await dev.shot("ixv_puddle")
		var pp: Vector3 = pud.global_position
		var toc: Vector3 = Vector3(-pp.x, 0, -pp.z).normalized()
		var vmax := [0.0]
		# run in from the room side, then along the counter both ways (props may block one way)
		for dir in [toc, toc.cross(Vector3.UP), -toc.cross(Vector3.UP)]:
			var start: Vector3 = pp + dir * 20.0 + Vector3.UP
			_teleport(p.pawn, start)
			rc.set_aim(atan2(dir.x, dir.z), 0.0)
			rc.state.move = Vector2(0, 1)
			for k in 110:
				await dev.wait(0.02)
				vmax[0] = maxf(vmax[0], Vector3(p.trooper.velocity.x, 0, p.trooper.velocity.z).length())
			rc.state.move = Vector2.ZERO
			dev.log_line("puddle run max speed %.1f  from %s to %s (puddle %s)" % [vmax[0], start, p.pawn.global_position, pp])
			if vmax[0] > 14.0:
				break
			await dev.wait(1.5)
		rc.state.move = Vector2.ZERO
		_ix_check(dev, "skid in the puddle (max speed %.1f)" % vmax[0], vmax[0] > 14.0)
	await _ixb_try(dev, p, "kitchen.tap", "toggle")
	# kettle: boils, clicks off by itself with a whistle (done counter)
	await _ixb_try(dev, p, "kitchen.kettle")
	await dev.wait(9.6)
	_ix_check(dev, "kettle boiled (whistle)", int(Interact.get_state("kitchen.kettle").get("done", 0)) >= 1)
	# dark kitchen: curtains shut + light off
	if Interact.find("kitchen.curtains"):
		await _ixb_try(dev, p, "kitchen.curtains")
		if bool(Interact.get_state("kitchen.light_switch").get("on", false)):
			await _ixb_try(dev, p, "kitchen.light_switch")
		await dev.wait(1.0)
		dev.camera_at(0, Vector3(50, 40, 50), Vector3(-20, 10, -20))
		await dev.wait(0.3)
		await dev.shot("ixv_kitchen_dark")
	m = await dev.start_match({"mode": "tdm", "bots": 0, "map": "living_room", "interactables": true})
	p = m.local_participants()[0]
	dev.script_controller(p)
	await dev.wait(0.5)
	var tv = Interact.find("living_room.tv")
	Interact.set_state("living_room.tv", {"on": true, "volume": 3})
	await dev.wait(0.3)
	_ix_check(dev, "TV at full volume masks footsteps near it", Interact.masks_step(tv.global_position + Vector3(20, 0, 0)))
	_ix_check(dev, "...but not across the room", not Interact.masks_step(tv.global_position + Vector3(-150, 0, 0)))
	Interact.set_state("living_room.tv", {"volume": 1})
	await dev.wait(0.2)
	_ix_check(dev, "normal volume: no mask", not Interact.masks_step(tv.global_position))
	dev.log_line("ixversus done")


## Fresh-process static memory of one room: --on=0/1 (objects), after build and with everything open.
func sc_ixmem1(dev: Node) -> void:
	var room := str(dev.args.get("map", "living_room"))
	var on: bool = str(dev.args.get("on", "1")) == "1"
	var m = await dev.start_match({"mode": "tdm", "bots": 0, "map": room, "interactables": on})
	await dev.wait(3.0)
	var a0 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	if on and str(dev.args.get("steps", "0")) == "1":
		for id in Interact.live_ids():
			var st: Dictionary = Interact.get_state(id)
			if (id as String).get_slice(".", 1) in str(dev.args.get("skip", "")).split("+"):
				continue
			await dev.wait(1.5)
			var b0 := Performance.get_monitor(Performance.MEMORY_STATIC)
			if st.has("open") and not Interact.find(id).has_method("_pull_out"):
				Interact.set_state(id, {"open": true})
			elif st.has("on"):
				Interact.set_state(id, {"on": true})
			else:
				continue
			await dev.wait(0.6)
			var dm := (Performance.get_monitor(Performance.MEMORY_STATIC) - b0) / 1048576.0
			if absf(dm) > 0.02:
				dev.log_line("IXMEM1 step %s %+.2f MB" % [id, dm])
	if on:
		Interact.dev_open_all()
	await dev.wait(3.0)
	var a1 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	dev.log_line("IXMEM1 %s on=%s built %.2f open %.2f nodes %d" % [room, on, a0, a1, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


## Static memory: each interact script loaded alone (boot), then the living room with objects on, by stage.
func sc_ixmem(dev: Node) -> void:
	var keep := []
	var tot := 0.0
	for f in ["interactable", "interact_item", "interact_fx", "objects/hinge", "objects/toggle", "objects/press", "objects/tv",
			"objects/remote", "objects/book", "objects/appliances", "objects/bath", "objects/bedroom", "objects/curtains",
			"objects/room_light", "objects/tap", "objects/toaster", "objects/drawer", "objects/fridge", "objects/pickup", "objects/puddle"]:
		var m0 := Performance.get_monitor(Performance.MEMORY_STATIC)
		keep.append(load("res://src/interact/%s.gd" % f))
		var dm := (Performance.get_monitor(Performance.MEMORY_STATIC) - m0) / 1048576.0
		tot += dm
		dev.log_line("IXMEM script %-22s %.2f MB" % [f, dm])
	dev.log_line("IXMEM scripts total %.2f MB" % tot)
	if dev.args.get("free_scripts", "0") == "1":
		keep.clear()
	var room := str(dev.args.get("map", "living_room"))
	for on in [false, true]:
		var m = await dev.start_match({"mode": "tdm", "bots": 0, "map": room, "interactables": on})
		await dev.wait(2.0)
		var a0 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		if on:
			Interact.dev_open_all()
			await dev.wait(3.0)
		var a1 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		dev.log_line("IXMEM %s objects %s: built %.1f MB, all open %.1f MB, nodes %d" % [room, on, a0, a1, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		# unique meshes (CPU-side vertex data estimate) and materials, overall and under Interactables
		var meshes := {}
		var ix_meshes := {}
		var mats := {}
		for mi in m.world_root.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (mi as MeshInstance3D).mesh
			if mesh == null:
				continue
			var under_ix := false
			var n: Node = mi
			while n != null and n != m.world_root:
				if n.get_script() != null and n.has_method("default_state"):
					under_ix = true
					break
				n = n.get_parent()
			var bytes := 0
			if mesh is ArrayMesh:
				for si in (mesh as ArrayMesh).get_surface_count():
					bytes += (mesh as ArrayMesh).surface_get_array_len(si) * 32 + (mesh as ArrayMesh).surface_get_array_index_len(si) * 4
			meshes[mesh.get_instance_id()] = bytes
			if under_ix:
				ix_meshes[mesh.get_instance_id()] = bytes
			if (mi as MeshInstance3D).material_override:
				mats[(mi as MeshInstance3D).material_override.get_instance_id()] = true
		var sum := func(d: Dictionary) -> float:
			var t := 0
			for k in d:
				t += int(d[k])
			return t / 1048576.0
		dev.log_line("IXMEM   meshes %d (%.2f MB est), under objects %d (%.2f MB), materials %d, resources %d" % [meshes.size(), sum.call(meshes), ix_meshes.size(), sum.call(ix_meshes), mats.size(), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)])
		var cbytes := 0
		var ckeys := []
		for k in MeshGen._cache:
			var v = MeshGen._cache[k]
			if v is ArrayMesh:
				var by := 0
				for si in (v as ArrayMesh).get_surface_count():
					by += (v as ArrayMesh).surface_get_array_len(si) * 32 + (v as ArrayMesh).surface_get_array_index_len(si) * 4
				cbytes += by
				ckeys.append([by, str(k)])
		ckeys.sort_custom(func(x, y): return x[0] > y[0])
		dev.log_line("IXMEM   MeshGen cache %d entries (%.2f MB est), Mats cache %d; biggest: %s" % [MeshGen._cache.size(), cbytes / 1048576.0, Mats._cache.size(), str(ckeys.slice(0, 8))])
		dev.set_meta("ix_keys_%s" % on, ckeys.map(func(x): return x[1]))
		if on:
			var before: Array = dev.get_meta("ix_keys_false", [])
			var newk := []
			var nb := 0
			for e in ckeys:
				if not (e[1] in before):
					newk.append(e)
					nb += int(e[0])
			dev.log_line("IXMEM   new cache meshes with objects on: %d (%.2f MB est): %s" % [newk.size(), nb / 1048576.0, str(newk.slice(0, 20))])
		if on and dev.args.get("free_groups", "1") == "1":
			# what each kind of object costs: free all of one script's objects, read the drop
			var groups := {}
			for id in Interact.live_ids():
				var n = Interact.find(id)
				if n == null:
					continue
				var key: String = (n.get_script() as Script).resource_path.get_file()
				if not groups.has(key):
					groups[key] = []
				groups[key].append(n)
			for key in groups:
				var b0 := Performance.get_monitor(Performance.MEMORY_STATIC)
				var nn := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
				for n in groups[key]:
					if is_instance_valid(n):
						n.free()
				await dev.frames(3)
				dev.log_line("IXMEM   free %-16s x%-3d -> %.2f MB, %d nodes" % [key, (groups[key] as Array).size(), (b0 - Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0, nn - Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


## A room restored mid-build with its light switch on must come up lit (no add_child error): ch.6 (day),
## bedroom.light_switch on in the registry, then a story teleport into the bedroom.
func sc_ixswitch(dev: Node) -> void:
	var sc = load("res://src/dev/story_scenarios.gd").new()
	sc.dev = dev
	var SS = load("res://src/story/story_state.gd")
	var st = SS.new()
	st.slot = 2
	st.chapter = 6
	st.room = "living_room"
	st.marker = "living_room.door"
	st.toys_unlocked = ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"]
	st.save()
	SS.set_current(null)
	load("res://src/story/story_launch.gd").start(2, false)
	await dev.wait(0.5)
	await sc._attach()
	Interact.set_state("bedroom.light_switch", {"on": true})
	sc.d.teleport_to(sc.p.pawn, "bedroom.door")
	await dev.wait(2.0)
	var sw = Interact.find("bedroom.light_switch")
	var lamps: Array = Game.match_node.world_root.find_children("SwitchLamp", "OmniLight3D", true, false)
	var lit := false
	for l in lamps:
		if (l as Node3D).is_visible_in_tree():
			lit = true
	dev.log_line("IXSWITCH switch %s on=%s, SwitchLamp nodes %d, lit %s" % ["found" if sw else "MISSING", Interact.get_state("bedroom.light_switch").get("on"), lamps.size(), lit])
	await dev.shot("switch_bedroom_lit")


## Steam on the bathroom mirror (state {steam: true}): ch.3 save, the bathroom, the camera on the glass.
func sc_ixsteam(dev: Node) -> void:
	var sc = load("res://src/dev/story_scenarios.gd").new()
	sc.dev = dev
	var SS = load("res://src/story/story_state.gd")
	var st = SS.new()
	st.slot = 2
	st.chapter = 3
	st.room = "bathroom"
	st.marker = "bathroom.vanity_top"
	st.toys_unlocked = ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"]
	st.save()
	SS.set_current(null)
	load("res://src/story/story_launch.gd").start(2, false)
	await dev.wait(0.5)
	await sc._attach()
	sc.d.teleport_to(sc.p.pawn, "bathroom.vanity_top")
	await dev.wait(2.0)
	var cab = Interact.find("bathroom.mirror_cabinet")
	dev.log_line("IXSTEAM cabinet %s, steam meta %s" % ["found" if cab else "MISSING", cab.has_meta("steam") if cab else false])
	if cab:
		var c: Vector3 = (cab as Node3D).global_transform * (cab.get_meta("steam")[0] as Vector3)
		dev.camera_at(0, c + (cab as Node3D).global_transform.basis * Vector3(0, 2, 30), c)
	await dev.wait(0.5)
	await dev.shot("steam_00_clear")
	Interact.set_state("bathroom.mirror_cabinet", {"steam": true})
	await dev.wait(0.6)
	await dev.shot("steam_01_on")
	TranslationServer.set_locale("fr")
	Interact.set_state("bathroom.mirror_cabinet", {"steam": false})
	await dev.wait(0.2)
	Interact.set_state("bathroom.mirror_cabinet", {"steam": true})
	await dev.wait(0.6)
	await dev.shot("steam_02_fr")
	TranslationServer.set_locale("en")
	Interact.set_state("bathroom.mirror_cabinet", {"open": true})
	await dev.wait(1.0)
	await dev.shot("steam_03_open")
	Interact.set_state("bathroom.mirror_cabinet", {"open": false, "steam": false})
	await dev.wait(1.0)
	await dev.shot("steam_04_off")
	dev.log_line("IXSTEAM done, state %s" % str(Interact.get_state("bathroom.mirror_cabinet")))
	dev.camera_release(0)


## The winding, in real time (not completed by script): ch.7 resumed at the winding objective, the hold driven
## through the Interact registry's hold state like a held button, shots spaced through the 4 s.
func sc_ixwind(dev: Node) -> void:
	var sc = load("res://src/dev/story_scenarios.gd").new()
	sc.dev = dev
	var SD = load("res://src/story/story_data.gd")
	var SS = load("res://src/story/story_state.gd")
	var chap: Dictionary = SD.chapter(7)
	var quest: Dictionary = chap.quests[0]
	var idx := -1
	for i in (quest.objectives as Array).size():
		if str((quest.objectives[i] as Dictionary).get("target", "")) == "hallway.lantern":
			idx = i
	var st = SS.new()
	st.slot = 2
	st.chapter = 7
	st.room = "hallway"
	st.marker = "hallway.cabinet_top"
	st.toys_unlocked = ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"]
	st.quests[str(quest.id)] = {"status": "active", "obj": idx}
	st.save()
	SS.set_current(null)
	load("res://src/story/story_launch.gd").start(2, false)
	await dev.wait(0.5)
	await sc._attach()
	sc.d.teleport_to(sc.p.pawn, "hallway.cabinet_top")
	# let the objective start (Lumen set down on the box) and its line play
	var t := 0.0
	while t < 8.0:
		await dev.wait(0.25)
		t += 0.25
		if sc.d.dialogue and sc.d.dialogue.is_playing() and sc.d.dialogue.is_blocking():
			sc.d.dialogue.dev_advance()
	Interact.set_locked("hallway.lantern", false)
	Interact.set_state("hallway.light_switch", {"on": false}) # as in the chapter: the hall light is off
	var key = Interact.find("hallway.lantern")
	dev.log_line("IXWIND key %s" % ("found" if key else "MISSING"))
	if key == null:
		return
	var lpos: Vector3 = key.get_parent().get_parent().global_position
	dev.camera_at(0, lpos + Vector3(12.0, 2.0, 6.0), lpos + Vector3(1.5, 4.0, 0.0))
	await dev.wait(0.5)
	await dev.shot("wind_0_before")
	var pid: int = sc.p.id
	Interact._holds[pid] = {"id": "hallway.lantern", "t": 0.0, "need": 4.0, "verb": "use"}
	var held := 0.0
	var k := 1
	while held < 4.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		held += dt
		Interact._holds[pid] = {"id": "hallway.lantern", "t": held, "need": 4.0, "verb": "use"}
		if held >= 0.8 * k and k <= 4:
			await dev.shot("wind_%d_%.1fs" % [k, held])
			dev.log_line("IXWIND %.1f s: notch %d" % [held, key._notch])
			k += 1
	Interact._holds.erase(pid)
	Interact.dev_ignore_range = true
	var ok: bool = Interact.server_try(sc.p.pawn, "hallway.lantern", "use", true)
	Interact.dev_ignore_range = false
	dev.log_line("IXWIND wound -> %s" % ok)
	await dev.wait(0.6)
	await dev.shot("wind_5_full")
	await dev.wait(2.0)
	await dev.shot("wind_6_after")


## Story chapters 6-7 beats (interact lane): each beat resumed from a save at its objective, played in real
## time for a while (dialogue advanced slowly, cutscenes NOT skipped), screenshots every few seconds and the
## static-memory peak per beat. [--beats=c6_siege+c7_end] Use with --seed=1234 and -Engine "--fixed-fps 60".
func sc_ixbeats(dev: Node) -> void:
	var sc = load("res://src/dev/story_scenarios.gd").new()
	sc.dev = dev
	var SD = load("res://src/story/story_data.gd")
	var SS = load("res://src/story/story_state.gd")
	# [name, chapter, predicate on the objective, seconds, finish the objective by hand after this many s (-1 = no)]
	var beats := [
		["c6_siege", 6, func(o): return str(o.get("type", "")) == "survive", 30.0, -1.0],
		["c6_relight", 6, func(o): return str(o.get("target", "")) == "living_room.fireplace" and str(o.get("text", "")).begins_with("The fire"), 14.0, -1.0],
		["c6_dino", 6, func(o): return str(o.get("tag", "")) == "c6_dino", 35.0, -1.0],
		["c7_beams", 7, func(o): return str(o.get("type", "")) == "survive" and str(o.get("text", "")).begins_with("Lumen"), 30.0, -1.0, "c7_key", [["hallway.light_switch", {"on": false}]]],
		["c7_line", 7, func(o): return str(o.get("type", "")) == "survive" and str(o.get("text", "")).begins_with("Hold on"), 30.0, -1.0, "c7_key", [["hallway.light_switch", {"on": false}]]],
		["c7_shadow", 7, func(o): return str(o.get("tag", "")) == "shadow", 30.0, -1.0, "c7_key", [["hallway.light_switch", {"on": false}]]],
		["c6_crown", 6, func(o): return str(o.get("target", "")) == "living_room.sofa_cushion_1", 9.0, -1.0],
		["c6_scout", 6, func(o): return str(o.get("type", "")) == "race", 9.0, -1.0],
		["c6_wedge", 6, func(o): return str(o.get("tag", "")) == "c6_wedge", 10.0, -1.0],
		["c7_noa", 7, func(o): return str(o.get("target", "")) == "bedroom.night_light", 9.0, -1.0],
		["c7_out", 7, func(o): return str(o.get("text", "")).begins_with("Her light"), 9.0, -1.0],
		["c6_raid", 6, func(o): return str(o.get("type", "")) == "survive" and str(o.get("text", "")).begins_with("It worked"), 25.0, -1.0],
		["c6_chase", 6, func(o): return str(o.get("tag", "")) == "c6_thief", 12.0, -1.0],
		["c7_ambush", 7, func(o): return str(o.get("type", "")) == "survive" and str(o.get("text", "")).begins_with("Hold Noa"), 25.0, -1.0],
		["c7_clash", 7, func(o): return str(o.get("kind", "")) == "monkey" and str(o.get("type", "")) == "goto", 10.0, -1.0, "c7_key", [["hallway.light_switch", {"on": false}]]],
		["c6_video", 6, func(o): return str(o.get("key", "")) == "channel", 8.0, -1.0],
		["c6_song", 6, func(o): return str(o.get("type", "")) == "sequence" and "piano_key_6" in str(o.get("targets", [])), 8.0, -1.0],
		["c7_ram", 7, func(o): return str(o.get("tag", "")) == "c7_pile", 8.0, -1.0],
		["c7_end", 7, func(o): return str(o.get("target", "")) == "hallway.lantern", 115.0, 4.0, "c7_key", [["hallway.light_switch", {"on": false}]]],
		["c7_morning", 7, func(o): return str(o.get("cutscene", "")) == "c7_morning", 55.0, -1.0, "c7_key"],
		# ch.5 (night): an optional 6th entry names the quest when it isn't the chapter's first
		["c5_sam", 5, func(o): return str(o.get("hazard", "")) == "sam", 20.0, -1.0, "c5_night", [["hallway.light_switch", {"on": false}]]],
		["c5_kitchen", 5, func(o): return str(o.get("tag", "")) == "kpatrol", 14.0, -1.0, "c5_night", [["kitchen.light_switch", {"on": false}], ["hallway.light_switch", {"on": false}]]],
		["c5_drum", 5, func(o): return str(o.get("type", "")) == "survive", 45.0, -1.0, "c5_night", [["bathroom.light_switch", {"on": false}]], ["bathroom.washer", Vector3(-30, 24, -20)]],
		["c5_cat2", 5, func(o): return str(o.get("hazard", "")) == "cat", 16.0, -1.0],
		# 7th: object states a player has by then (the lamp off, the fire lit); 8th: a camera [look marker, offset]
		["c5_fish", 5, func(o): return str(o.get("type", "")) == "evade", 14.0, -1.0, "c5_cat", [["living_room.lamp", {"on": false}], ["living_room.fireplace", {"on": true}]]],
		["c5_tv", 5, func(o): return str(o.get("key", "")) == "on" and str(o.get("target", "")) == "living_room.tv", 16.0, 2.0, "c5_cat", [["living_room.lamp", {"on": false}], ["living_room.fireplace", {"on": true}]], ["living_room.tv_front", Vector3(-40, 24, 10)]],
		["c5_last", 5, func(o): return str(o.get("tag", "")) == "c5_last", 14.0, -1.0, "c5_moon", [["living_room.lamp", {"on": false}], ["living_room.fireplace", {"on": true}]], ["living_room.cat_flap", Vector3(36, 22, -30)]],
	]
	var only := str(dev.args.get("beats", ""))
	for b in beats:
		if only != "" and not (b[0] as String) in only.split("+"):
			continue
		var chap: Dictionary = SD.chapter(int(b[1]))
		var quest: Dictionary = chap.quests[0]
		if (b as Array).size() > 5:
			for qq in chap.quests:
				if str(qq.id) == str(b[5]):
					quest = qq
		var idx := -1
		for i in (quest.objectives as Array).size():
			if (b[2] as Callable).call(quest.objectives[i]):
				idx = i
				break
		if idx < 0:
			dev.log_line("IXBEAT %s: objective not found" % b[0])
			continue
		var st = SS.new()
		st.slot = 2
		st.chapter = int(b[1])
		var start_m := str(chap.get("start", "hallway.start"))
		st.room = start_m.get_slice(".", 0)
		st.marker = start_m
		st.toys_unlocked = ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"]
		if (b as Array).size() > 5:
			for qq in chap.quests:
				if str(qq.id) != str(quest.id):
					st.quests[str(qq.id)] = {"status": "done", "obj": 99}
		st.quests[str(quest.id)] = {"status": "active", "obj": idx}
		st.save()
		SS.set_current(null)
		load("res://src/story/story_launch.gd").start(2, false)
		await dev.wait(0.5)
		await sc._attach()
		var cp := str((quest.objectives[idx] as Dictionary).get("checkpoint", (quest.objectives[idx] as Dictionary).get("marker", "")))
		if cp != "" and not cp.contains("*"):
			sc.d.teleport_to(sc.p.pawn, cp)
		if (b as Array).size() > 6:
			for sp in b[6]:
				Interact.set_state(str(sp[0]), sp[1])
			await dev.wait(0.5)
			dev.log_line("IXBEAT %s: states %s" % [b[0], str(b[6].map(func(sp): return "%s=%s" % [sp[0], Interact.get_state(str(sp[0]))]))])
		var t := 0.0
		var peak := 0.0
		var next_shot := 1.5
		var n := 0
		var last_dlg := 0.0
		var done_by_hand := false
		while t < float(b[3]):
			await dev.wait(0.25)
			t += 0.25
			# the chapter only (THE END returns to the menu, which builds its own room)
			if is_instance_valid(sc.d) and not sc._obj().ends_with("chapter_end"):
				peak = maxf(peak, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
			if float(b[4]) >= 0.0 and t >= float(b[4]) and not done_by_hand:
				done_by_hand = true
				var lid := str((quest.objectives[idx] as Dictionary).get("target", ""))
				if str((quest.objectives[idx] as Dictionary).get("type", "")) == "state":
					var ob: Dictionary = quest.objectives[idx]
					Interact.set_state(lid, {str(ob.key): ob.value})
					dev.log_line("IXBEAT %s: %s %s = %s by hand" % [b[0], lid, ob.key, ob.value])
					continue
				Interact.set_locked(lid, false)
				await dev.wait(1.0) # the key attaches to Lumen once unlocked (Interact polls twice a second)
				Interact.dev_ignore_range = true
				var ok: bool = Interact.server_try(sc.p.trooper if sc.p.trooper else sc.p.pawn, lid, "use", true)
				Interact.dev_ignore_range = false
				dev.log_line("IXBEAT %s: %s by hand -> %s" % [b[0], lid, ok])
			if (b as Array).size() > 7 and is_instance_valid(sc.d):
				var look: Vector3 = sc.d.marker_pos(str(b[7][0]))
				var rb: Basis = sc.d.room_xform(str(b[7][0]).get_slice(".", 0)).basis # offset is room-local
				dev.camera_at(0, look + rb * (b[7][1] as Vector3), look + Vector3.UP * 4.0)
			if t >= next_shot:
				dev.log_line("IXMEMT %s t=%.0f %.1f MB %s cut=%s" % [b[0], t, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, sc._obj() if is_instance_valid(sc.d) else "-", (sc.d.cutscene._i if is_instance_valid(sc.d) and sc.d.cutscene else -9)])
				next_shot = t + 3.0
				await dev.shot("beat_%s_%02d" % [b[0], n])
				n += 1
			# read each line for ~2.5 s (a shot first), never skip a cutscene
			if not is_instance_valid(sc.d):
				break
			if sc.d.dialogue and sc.d.dialogue.is_playing() and sc.d.dialogue.is_blocking() and t - last_dlg > 2.5:
				await dev.shot("beat_%s_%02d_line" % [b[0], n])
				n += 1
				sc.d.dialogue.dev_advance()
				last_dlg = t
		dev.log_line("IXBEAT %s: static peak %.1f MB over %.0f s, objective now %s" % [b[0], peak, t, sc._obj() if is_instance_valid(sc.d) else "(ended)"])
		dev.camera_release(0)


## Toy challenges, cheap check: each ix_ch_* file loads, starts, possesses its toy and sets up its course
## objective (no autopilot run). [--only=ix_ch_bed]
func sc_ixchk(dev: Node) -> void:
	var sc = load("res://src/dev/story_scenarios.gd").new()
	sc.dev = dev
	var only := str(dev.args.get("only", "ix_ch_"))
	var ok_n := 0
	var all := []
	for q in load("res://src/story/story_data.gd").side_quests():
		if str(q.id).begins_with(only):
			all.append(q)
	for sq in all:
		var st = load("res://src/story/story_state.gd").new()
		st.slot = 2
		st.chapter = int(sq.get("chapter", 1))
		var c: Dictionary = load("res://src/story/story_data.gd").chapter(st.chapter)
		st.room = str(sq.get("room", c.room))
		st.marker = st.room + ".start"
		st.toys_unlocked = ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"]
		for q in c.get("quests", []):
			st.quests[str(q.id)] = {"status": "done", "obj": 99}
		st.save()
		load("res://src/story/story_state.gd").set_current(null)
		load("res://src/story/story_launch.gd").start(2, false)
		await dev.wait(0.5)
		await sc._attach()
		await dev.wait(0.5)
		if not sc.d.state.quests.has(str(sq.id)):
			sc.d._start_quest(str(sq.id))
		if sq.has("start") and sc._has_pawn():
			sc.d.teleport_to(sc.p.pawn, str(sq.start)) # as the journal's Retry does
		var kind := ""
		for o in sq.objectives:
			if str(o.get("type", "")) == "possess":
				kind = str(o.kind)
		var t := 0.0
		var q: Dictionary = {}
		var o: Dictionary = {}
		while t < 12.0:
			await dev.wait(0.3)
			t += 0.3
			if sc.d.dialogue.is_blocking():
				sc.d.dialogue.dev_advance()
				continue
			q = {}
			for a in sc.d.active:
				if a.id == str(sq.id):
					q = a
			if q.is_empty():
				continue
			o = sc.d.current_objective(q)
			if str(o.get("type", "")) == "possess":
				if sc._has_pawn() and not sc.p.pawn.is_toy:
					# the chapter's friend of that kind may be in another room (Seven stays in the kitchen in ch.2):
					# walk over to it first, as a player would
					for ct in c.get("toys", []):
						if str(ct.get("type", "")) == kind:
							sc.d.teleport_to(sc.p.pawn, str(ct.get("marker", "")))
							await dev.wait(2.0)
							break
				await sc._be(kind)
				continue
			if str(o.get("type", "")) == "goto" and sc._has_pawn(): # a challenge on foot: step onto its start
				sc.d.teleport_to(sc.p.pawn, str(o.get("marker", "")))
				continue
			break
		var ty := str(o.get("type", ""))
		var good: bool = not q.is_empty() and ty in ["race", "sequence", "defeat", "stealth"] and (kind == "" or (sc.p.pawn != null and sc.p.pawn.kind == kind))
		var extra := ""
		if ty == "race":
			for cp in o.get("checkpoints", []):
				if sc.d.marker_xform(str(cp)) == Transform3D.IDENTITY:
					good = false
					extra += " unknown marker " + str(cp)
		dev.log_line("IXCHK %s %s: objective %s, pawn %s%s" % ["PASS" if good else "FAIL", sq.id, ty, sc.p.pawn.kind if sc.p.pawn else "-", extra])
		if good:
			ok_n += 1
	dev.log_line("IXCHK RESULT %d / %d" % [ok_n, all.size()])
	if ok_n < all.size():
		dev.exit_code = 6


## Toy challenges: every ix_ch_* course drawn as hoops in the apartment, one shot from its start.
func sc_ixcourses(dev: Node) -> void:
	var m = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "hallway",
		"time_limit": 9999.0, "score_limit": 99999})
	for rid in m.house.recs:
		m.house.preload_room(rid)
	await dev.wait(10.0)
	var da := DirAccess.open("res://assets/story/side/")
	var files: Array = []
	for f in da.get_files():
		if f.begins_with("ix_ch_") and f.ends_with(".json"):
			files.append(f)
	files.sort()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.8, 0.2)
	var only := str(dev.args.get("only", ""))
	for f in files:
		if only != "" and not (f as String).contains(only):
			continue
		var q: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/story/side/" + f))
		var cps: Array = []
		for o in q.get("objectives", []):
			for c in o.get("checkpoints", []):
				cps.append(c)
			for t in o.get("targets", []):
				cps.append(t)
			for a in o.get("on_start", []):
				if a.has("marker"):
					cps.append(a.marker)
		var hoops: Array = []
		var pts: Array = []
		for c in cps:
			var pos: Vector3
			if Interact.find(c) != null:
				pos = Interact.find(c).focus_global()
			else:
				pos = m.house.marker(c).origin
			pts.append(pos)
			var tor := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 5.4
			tm.outer_radius = 6.0
			tor.mesh = tm
			tor.material_override = mat
			m.world_root.add_child(tor)
			tor.global_position = pos + Vector3.UP * 3.0
			tor.rotation.x = PI * 0.5
			hoops.append(tor)
		if pts.size() >= 2:
			var start: Vector3 = pts[0]
			# the start must stand on clear floor (nav reaches it): a toy-sized box there must hit nothing solid
			var box := BoxShape3D.new()
			box.size = Vector3(4.0, 5.0, 4.0)
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = box
			sq.transform = Transform3D(Basis.IDENTITY, start + Vector3.UP * 3.2)
			sq.collision_mask = Layers.WORLD | Layers.PROPS
			var hits: Array = m.get_world_3d().direct_space_state.intersect_shape(sq, 4)
			dev.log_line("COURSE START %s %s" % [f, "clear" if hits.is_empty() else "BLOCKED by %s" % str(hits.map(func(h): return (h.collider as Node).name))])
			# from above the middle of the course (inside the room), looking at the start
			var mid := Vector3.ZERO
			for pp in pts:
				mid += pp
			mid /= float(pts.size())
			var back: Vector3 = mid - start
			back.y = 0.0
			var cam: Vector3 = start + (back.normalized() * minf(back.length() + 10.0, 60.0) if back.length() > 1.0 else Vector3(0, 0, 20))
			cam.y = maxf(start.y, mid.y) + 35.0
			# the clearest of a few viewpoints around the start (walls, ceiling and furniture block the others)
			var best := cam
			var best_free := -1.0
			for cand in [cam, start + Vector3(25, 18, 25), start + Vector3(-25, 18, 25), start + Vector3(25, 18, -25), start + Vector3(-25, 18, -25)]:
				var rq := PhysicsRayQueryParameters3D.create(start + Vector3.UP * 2.0, cand)
				rq.collision_mask = Layers.WORLD | Layers.PROPS
				var hit: Dictionary = m.get_world_3d().direct_space_state.intersect_ray(rq)
				var free: float = (cand - start).length() if hit.is_empty() else ((hit.position as Vector3) - start).length() - 2.0
				if free > best_free:
					best_free = free
					best = cand if hit.is_empty() else start + ((hit.position as Vector3) - start).normalized() * maxf(free, 3.0)
			if str(dev.args.get("view", "top")) == "top" and not (f as String).contains("hall_"):
				# from just under the ceiling, nearly straight down: the start hoop and what's around it
				best = Vector3(start.x, minf(start.y + 45.0, 86.0), start.z + 14.0)
			dev.camera_at(0, best, start)
			await dev.wait(0.6)
			await dev.shot((f as String).get_basename())
			dev.log_line("COURSE %s %d checkpoints, start %s" % [f, pts.size(), start.snapped(Vector3.ONE * 0.1)])
		for h in hoops:
			h.queue_free()
	dev.camera_release(0)


## Every object id in the apartment (all rooms preloaded), for writing story data.
func sc_ixids(dev: Node) -> void:
	var m = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "hallway",
		"time_limit": 9999.0, "score_limit": 99999})
	for rid in m.house.recs:
		m.house.preload_room(rid)
	await dev.wait(12.0)
	var ids: Array = Interact.live_ids()
	ids.sort()
	var out := []
	for id in ids:
		if not (id as String).contains(".book_"):
			out.append("%s %s" % [id, Interact.get_state(id)])
	dev.log_line("IXIDS
" + "
".join(out))
	var mk := []
	for rid in m.house.recs:
		var ms: Dictionary = (m.house.recs[rid].room as Dictionary).get("markers", {})
		for k in ms:
			var xf: Transform3D = m.house.marker("%s.%s" % [rid, k])
			mk.append("%s.%s %s" % [rid, k, xf.origin.snapped(Vector3.ONE * 0.1)])
	mk.sort()
	dev.log_line("IXMARKERS
" + "
".join(mk))
	for rid in m.house.recs:
		dev.log_line("IXXFORM %s %s" % [rid, m.house.recs[rid].xform])
	var nl = Interact.find("bedroom.night_light")
	if nl:
		dev.log_line("IXXFORM night_light at %s" % nl.global_position)


## Darkness: curtains shut, then the light switch on (shots: base, dark, lamp). --map=kitchen etc.
func sc_ixdark(dev: Node) -> void:
	var room := str(dev.args.get("map", "bedroom"))
	var m = await dev.start_match({"mode": "tdm", "bots": 0, "map": room, "interactables": true})
	var p = m.local_participants()[0]
	dev.script_controller(p)
	await dev.wait(0.5)
	dev.camera_at(0, Vector3(40, 40, 40), Vector3(-20, 10, -20))
	await dev.wait(0.5)
	await dev.shot("d0_base")
	Interact.set_state(room + ".curtains", {"open": false})
	await dev.wait(2.0)
	await dev.shot("d1_dark")
	Interact.set_state(room + ".light_switch", {"on": true})
	await dev.wait(1.5)
	await dev.shot("d2_lamp")


## Story memory per chapter start (Low): kept free of the story test harness (it would add ~0.3 MB of
## compiled script that real play never loads), so story classes are only reached through load().
func sc_story_budget(dev: Node) -> void:
	_bench_seed(dev)
	# story Low: work at <= 178 MB (warn above), fail above 180 (docs/STORY.md §15; was 173 / 175 before
	# the radio and barks merges, 2026-12-13, same +5 MB as the Low match profiles in mem_budget.gd)
	var limit := float(dev.args.get("limit", "180"))
	var target := float(dev.args.get("target", "178"))
	var chapters := str(dev.args.get("chapters", "1+2+3+4+5+6+7")).split("+")
	var worst := 0.0
	var data: Variant = load("res://src/story/story_data.gd")
	var state_cls: Variant = load("res://src/story/story_state.gd")
	var launch: Variant = load("res://src/story/story_launch.gd")
	dev.log_line("STORY BUDGET boot static %.1f MB" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	for c in chapters:
		var st: Object = state_cls.new()
		st.set("slot", 2)
		st.set("chapter", 7 if c == "pg" else int(c))
		var ch: Dictionary = data.call("postgame") if c == "pg" else data.call("chapter", int(c))
		if c == "pg": # post-game free play: every side quest open at once
			st.set("flags", {"story_done": true})
			st.set("quests", {"c7_key": {"status": "done", "obj": 99}})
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
			# measure in another room of the chapter (free play: wherever the player wanders)
			var route := str(dev.args.get("room", "")).split("+") # a walk through several rooms, measured at the end
			var rm := route[route.size() - 1]
			var hero_p: Variant = Game.match_node.local_participants()[0]
			for stop in route:
				dir.call("teleport_to", hero_p.pawn, stop + ".start")
				await dev.wait(8.0)
			var kinds := {}
			for n in get_tree().get_nodes_in_group("toys"):
				kinds[str(n.get("kind"))] = int(kinds.get(str(n.get("kind")), 0)) + 1
			var side_toys: Array = []
			for q in dir.get("active"):
				for st_t in (q.def as Dictionary).get("toys", []):
					side_toys.append("%s:%s" % [q.id, st_t.get("type", "")])
			dev.log_line("STORY BUDGET ch%s in %s: toys %s; side-quest toys %s" % [c, rm, kinds, side_toys])
		if dev.args.has("inplay"):
			# in-play worst case: one of every enemy kind the chapter (and its side quests) can spawn, at once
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
			dev.log_line("STORY BUDGET ch%s in-play: enemy kinds %s" % [c, kinds.keys()])
		dev.ws_now()
		var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		worst = maxf(worst, mem)
		dev.log_line("STORY BUDGET ch%s: static %.1f MB  ws %.0f MB  vid %.0f MB  nodes %d" % [c, mem, dev.ws_mb,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		# session drift probe: what grows from chapter to chapter
		dev.log_line("STORY DRIFT ch%s: objs %d res %d | Mats %d MeshGen %d Rig %d Fx %d/%d/%d Particles %d/%d Corpse %d Sfx %d" % [c,
			Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			Mats._cache.size(), MeshGen._cache.size(), RigSkin._cache.size(), Fx._burst_mats.size(), Fx._fx_mats.size(),
			Fx._spark_meshes.size(), Particles._pm_cache.size(), Particles._chip_cache.size(), Corpse._shapes.size(), Sfx._streams.size()])
	var ok := worst <= limit
	if ok and worst > target:
		dev.log_line("STORY BUDGET WARNING: worst static %.1f MB is above the %.1f MB working target" % [worst, target])
	dev.log_line("STORY BUDGET RESULT: worst static %.1f MB / %.1f  %s" % [worst, limit, "PASS" if ok else "FAIL"])
	if not ok:
		dev.exit_code = 4


## Static memory of each story script, loaded one by one in dependency-free order (this function must
## not name any story class: that would compile them all first).
func sc_story_mem(dev: Node) -> void:
	var keep: Array = []
	# everything a story match needs anyway (house, bots, interact, toys...) first
	var m_pre := Performance.get_monitor(Performance.MEMORY_STATIC)
	var stack: Array = ["res://src/"]
	while not stack.is_empty():
		var dpath: String = stack.pop_back()
		var dd := DirAccess.open(dpath)
		if dd == null:
			continue
		for sub in dd.get_directories():
			if not (sub in ["story", "dev", "editor"]):
				stack.append(dpath + sub + "/")
		for f in dd.get_files():
			if f.ends_with(".gd"):
				keep.append(load(dpath + f))
	dev.log_line("STORY MEM non-story scripts not yet loaded at boot: %.2f MB" % ((Performance.get_monitor(Performance.MEMORY_STATIC) - m_pre) / 1048576.0))
	# leaves first, so each line is (mostly) that script's own cost; the director pulls the rest
	var paths: Array = []
	for f in ["story_markers", "story_api", "story_state", "pickup_looks", "story_mood", "ui/voice", "ui/portrait",
			"story_rooms", "story_data", "story_launch", "story_lantern", "story_pickup", "story_placeholder",
			"story_enemy_controller", "story_enemies", "ui/journal", "ui/story_menu", "ui/cutscene", "ui/dialogue_box",
			"ui/story_hud", "story_director", "mode_story"]:
		paths.append("res://src/story/%s.gd" % f)
	var total := 0.0
	for pth in paths:
		var m0 := Performance.get_monitor(Performance.MEMORY_STATIC)
		keep.append(load(pth))
		var dm := (Performance.get_monitor(Performance.MEMORY_STATIC) - m0) / 1048576.0
		total += dm
		dev.log_line("STORY MEM %-48s %6.2f MB" % [pth, dm])
	dev.log_line("STORY MEM scripts total %.2f MB" % total)
	var m4 := Performance.get_monitor(Performance.MEMORY_STATIC)
	keep.append(load("res://src/dev/story_scenarios.gd"))
	dev.log_line("STORY MEM test harness (story_scenarios.gd) %.2f MB" % ((Performance.get_monitor(Performance.MEMORY_STATIC) - m4) / 1048576.0))


func sc_monprobe(dev: Node) -> void:
	await _house().sc_monprobe(dev)


func sc_house_quitbuild(dev: Node) -> void:
	await _house().sc_house_quitbuild(dev)


## Spoken story lines (docs/VOICE.md), headless-safe: how many dialogue lines have a clip per language,
## that clips load on demand and are freed (static memory back to where it was), and that the dialogue
## box plays a clip instead of the mumble and drops it when the conversation ends.
##   shot.ps1 -Scenario voice_lines -Headless
func sc_voice_lines(dev: Node) -> void:
	var vl: Variant = load("res://src/story/ui/voice_lines.gd")
	var data: Variant = load("res://src/story/story_data.gd")
	var lines: Array = []
	for n in range(1, 8):
		var all: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/story/dialogue/ch%d.json" % n))
		for id in (all as Dictionary):
			lines.append_array((all as Dictionary)[id].get("lines", []))
	for q in data.call("side_quests"):
		for id in (q as Dictionary).get("dialogue", {}):
			lines.append_array(q.dialogue[id].get("lines", []))
	var ok := true
	var prev_locale := TranslationServer.get_locale()
	for lang in ["en", "fr"]:
		TranslationServer.set_locale(lang)
		var found := 0
		var spoken := 0
		for ln in lines:
			var en := str(ln.get("en", ""))
			if en.to_lower() == en.to_upper():
				continue # "..." lines are silent
			spoken += 1
			if ResourceLoader.exists(vl.call("path", str(ln.get("who", "pip")), en)):
				found += 1
		dev.log_line("VOICE %s: %d / %d spoken dialogue lines have a clip" % [lang, found, spoken])
	# memory: load and drop 40 clips one after another
	TranslationServer.set_locale("en")
	var m0 := Performance.get_monitor(Performance.MEMORY_STATIC)
	var peak := 0.0
	var loaded := 0
	for ln in lines.slice(0, 120):
		var c: AudioStream = vl.call("clip", str(ln.get("who", "pip")), str(ln.get("en", "")))
		if c == null:
			continue
		loaded += 1
		peak = maxf(peak, Performance.get_monitor(Performance.MEMORY_STATIC) - m0)
		c = null
		if loaded >= 40:
			break
	await dev.frames(2)
	var m1 := Performance.get_monitor(Performance.MEMORY_STATIC)
	dev.log_line("VOICE memory: %d clips loaded one at a time, peak +%.1f KB, after +%.1f KB static" % [loaded, peak / 1024.0, (m1 - m0) / 1024.0])
	if loaded > 0 and (m1 - m0) > 256 * 1024:
		dev.log_line("VOICE FAIL: clips are not freed")
		ok = false
	# the dialogue box: a voiced line plays its clip, the conversation's end frees it
	var box: Control = load("res://src/story/ui/dialogue_box.gd").new()
	add_child(box)
	await dev.frames(1)
	var voiced: Dictionary = {}
	for ln in lines:
		if ResourceLoader.exists(vl.call("path", str(ln.get("who", "pip")), str(ln.get("en", "")))):
			voiced = ln
			break
	if voiced.is_empty():
		dev.log_line("VOICE: no clip found, dialogue box check skipped")
	else:
		box.call("play", {"mode": "scene", "lines": [voiced, {"who": "pip", "en": "...!"}]}, true)
		await dev.frames(3)
		var v: AudioStreamPlayer = box.get("_voice")
		var has := v.stream != null
		var cps := float(box.get("_cps"))
		dev.log_line("VOICE box: clip %s, %.1f s, text pace %.1f chars/s, mumble blips %d" % [has, v.stream.get_length() if has else 0.0, cps, (box.get("_blips") as Array).size()])
		if not has or not (box.get("_blips") as Array).is_empty():
			dev.log_line("VOICE FAIL: the box did not play the clip instead of the mumble")
			ok = false
		box.call("dev_advance")
		box.call("dev_advance")
		await dev.frames(2)
		box.call("dev_advance")
		box.call("dev_advance")
		await dev.frames(2)
		if box.call("is_playing") or v.stream != null:
			dev.log_line("VOICE FAIL: the clip outlived the conversation")
			ok = false
	box.queue_free()
	TranslationServer.set_locale(prev_locale)
	dev.log_line("VOICE CHECK %s" % ("OK" if ok else "FAILED"))


## Character barks (docs/BARKS.md): every kind and event in both languages, cooldowns, banks, dialogue wins.
##   shot.ps1 -Scenario barks -Headless -Timeout 600
func sc_barks(dev: Node) -> void:
	var n: Node = load("res://src/dev/barks_scenarios.gd").new()
	add_child(n)
	await n.run(dev)


# --- physics lane (docs/PHYSICS.md): collider audit + prop stress test, one batched headless run ---
#   shot.ps1 -Scenario propstress -Headless -Timeout 1800 -Engine "--fixed-fps 60" -Extra "--quality=2"

func sc_propstress(dev: Node) -> void:
	var n: Node = load("res://src/dev/physics_scenarios.gd").new()
	n.name = "PhysicsScenarios"
	n.set("sc", self)
	add_child(n)
	await n.sc_propstress(dev)


# --- intro lane (docs/INTRO.md): the pre-match team cinematic ---
#   shot.ps1 -Scenario intro [-Low] [-Extra "--mode=ctf,--map=kitchen"]   stills of every shot, skip test, match start
#   shot.ps1 -Scenario intro_kinds [-Low]                                 close-ups of all 11 kinds with their accessory

func _intro_sc() -> Node:
	var n: Node = load("res://src/dev/intro_scenarios.gd").new()
	n.name = "IntroScenarios"
	add_child(n)
	return n


func sc_intro(dev: Node) -> void:
	await _intro_sc().sc_intro(dev)


func sc_intro_kinds(dev: Node) -> void:
	await _intro_sc().sc_intro_kinds(dev)


func sc_intro_mem(dev: Node) -> void:
	await _intro_sc().sc_intro_mem(dev)


func sc_intro_net(dev: Node) -> void:
	await _intro_sc().sc_intro_net(dev)
