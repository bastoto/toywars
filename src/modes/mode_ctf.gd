class_name ModeCTF
extends GameMode
## Capture the Flag. Grab the enemy flag (on foot only), bring it to your own flag at home.
## Touch your own dropped flag to send it home. Flag carriers can't ride toys.

const TOUCH_RADIUS := 3.2
const DROP_RETURN_TIME := 20.0

## per team: {home: Vector3, pos: Vector3, state: "home"|"carried"|"dropped", carrier: Participant, timer, node}
var flags: Array[Dictionary] = []


func _init() -> void:
	mode_name = "Capture the Flag"
	team_based = true


func setup(match_node: Match) -> void:
	super.setup(match_node)
	score_limit = int(m.config.get("score_limit", 3))
	if score_limit > 10:
		score_limit = 3
	var homes := {}
	for f in m.info.get("flags", []):
		homes[f.team] = f.pos
	for team in 2:
		var home: Vector3 = homes.get(team, Vector3(-40 + team * 80, 0, 0))
		var node := _make_flag_node(team)
		m.world_root.add_child(node)
		node.global_position = home
		var base := _make_base(team)
		m.world_root.add_child(base)
		base.global_position = home
		flags.append({"team": team, "home": home, "pos": home, "state": "home", "carrier": null, "timer": 0.0, "node": node})


static func _make_flag_node(team: int) -> Node3D:
	var n := Node3D.new()
	n.name = "Flag%d" % team
	var c := Teams.color_of(team)
	var brass := Mats.toy(Color(0.92, 0.78, 0.4), 0.25, "metal")
	MeshGen.rcyl(0.13, 6.4, 0.05, Mats.toy(Color(0.88, 0.88, 0.9), 0.25, "metal"), Vector3(0, 3.2, 0), n, 10)
	MeshGen.sphere(0.32, brass, Vector3(0, 6.5, 0), n, 14)
	MeshGen.rcyl(0.75, 0.5, 0.2, Mats.toy(c.darkened(0.2), 0.4, "gloss"), Vector3(0, 0.25, 0), n, 18)
	MeshGen.rcyl(0.22, 0.5, 0.08, brass, Vector3(0, 0.7, 0), n, 10)
	var cloth := Node3D.new()
	cloth.name = "Cloth"
	cloth.position = Vector3(0, 5.2, 0)
	n.add_child(cloth)
	var plane := PlaneMesh.new()
	plane.orientation = PlaneMesh.FACE_X
	plane.size = Vector2(3.2, 2.0)
	plane.center_offset = Vector3(0, 0, 1.6)
	plane.subdivide_width = 20
	plane.subdivide_depth = 8
	var fm := ShaderMaterial.new()
	fm.shader = load("res://src/modes/flag.gdshader")
	fm.set_shader_parameter("color", c)
	fm.set_shader_parameter("emblem", Color(1.0, 0.97, 0.85))
	var fl := MeshGen.inst(plane, fm, Vector3(0, 0, 0.12), cloth)
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var tag := Label3D.new()
	tag.text = "FLAG"
	tag.font_size = 72
	tag.pixel_size = 0.02
	tag.outline_size = 16
	tag.modulate = c
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = false
	tag.position = Vector3(0, 8.0, 0)
	var f := UiTheme.font()
	if f:
		tag.font = f
	n.add_child(tag)
	return n


static func _make_base(team: int) -> Node3D:
	var n := Node3D.new()
	var c := Teams.color_of(team)
	MeshGen.rcyl(TOUCH_RADIUS, 0.35, 0.15, Mats.toy(c.lerp(Color.WHITE, 0.35), 0.4, "gloss"), Vector3(0, 0.17, 0), n, 40)
	MeshGen.rcyl(TOUCH_RADIUS * 0.72, 0.42, 0.15, Mats.toy(Color(0.97, 0.96, 0.92), 0.4, "gloss"), Vector3(0, 0.2, 0), n, 40)
	var em := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, TOUCH_RADIUS * 0.5, TOUCH_RADIUS * 0.22), 0.2, 0.06, "ctf_base_star"), Mats.toy(c, 0.35, "gloss"), Vector3(0, 0.45, 0), n)
	em.rotation.x = -PI * 0.5
	var ring := MeshGen.torus(TOUCH_RADIUS - 0.25, TOUCH_RADIUS, Mats.emissive(c, 1.5), Vector3(0, 0.3, 0), n)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


func _flag_of(team: int) -> Dictionary:
	return flags[team]


func can_possess(p: Participant, _toy: Pawn) -> bool:
	for f in flags:
		if f.carrier == p:
			return false
	return true


func on_kill(killer: Participant, victim: Participant) -> void:
	if killer and victim and killer != victim and killer.team != victim.team:
		killer.score += 1


func on_trooper_died(p: Participant, pos: Vector3) -> void:
	for f in flags:
		if f.carrier == p:
			f.carrier = null
			f.state = "dropped"
			f.pos = m.nav_closest(pos) if m.nav_ready else pos
			f.timer = DROP_RETURN_TIME
			m.feed("%s dropped the %s flag!" % [p.name, "Green" if f.team == 0 else "Orange"], Teams.color_of(f.team))
			Sfx.play_ui("flag_drop")


func tick(delta: float) -> void:
	for f in flags:
		var node: Node3D = f.node
		match f.state:
			"carried":
				var cp: Participant = f.carrier
				if cp == null or cp.pawn == null or not is_instance_valid(cp.pawn) or not cp.pawn.alive:
					on_trooper_died(cp, f.pos)
				else:
					f.pos = cp.pawn.global_position
					node.global_position = f.pos + Vector3(0, 1.2, 0.6)
					node.scale = Vector3.ONE * 0.6
			"dropped":
				f.timer -= delta
				node.global_position = f.pos
				node.scale = Vector3.ONE
				if f.timer <= 0.0:
					_return_flag(f, null)
			"home":
				node.global_position = f.home
				node.scale = Vector3.ONE
		var cloth := node.get_node("Cloth") as Node3D
		cloth.rotation.y = sin(m.elapsed * 3.0 + f.team) * 0.25
	# touches
	for p in m.participants:
		var pawn := p.pawn
		if pawn == null or not is_instance_valid(pawn) or not pawn.alive or not (pawn is Trooper) or p.team < 0:
			continue
		var pos := pawn.global_position
		var own: Dictionary = flags[p.team]
		var enemy: Dictionary = flags[1 - p.team]
		# pick up enemy flag (home or dropped)
		if enemy.state != "carried" and pos.distance_to(enemy.pos if enemy.state == "dropped" else enemy.home) < TOUCH_RADIUS:
			enemy.state = "carried"
			enemy.carrier = p
			m.feed("%s grabbed the %s flag!" % [p.name, "Green" if enemy.team == 0 else "Orange"], p.color)
			Sfx.play_ui("flag_take")
			Barks.event(pawn, "flag_take")
		# return own dropped flag
		if own.state == "dropped" and pos.distance_to(own.pos) < TOUCH_RADIUS:
			_return_flag(own, p)
		# capture: carrying enemy flag, standing at own home with own flag home
		if enemy.carrier == p and own.state == "home" and pos.distance_to(own.home) < TOUCH_RADIUS:
			team_scores[p.team] += 1
			p.score += 5
			_return_flag(enemy, null)
			m.feed("%s CAPTURED the flag!" % p.name, p.color)
			Sfx.play_ui("flag_capture")
			Barks.event(pawn, "flag_capture")


func _return_flag(f: Dictionary, by: Participant) -> void:
	f.state = "home"
	f.carrier = null
	f.pos = f.home
	(f.node as Node3D).global_position = f.home
	if by:
		by.score += 1
		m.feed("%s returned the flag" % by.name, by.color)
		Barks.event(by.pawn, "flag_return")
	Sfx.play_ui("flag_return")


func net_state() -> Dictionary:
	var s := super.net_state()
	var fl: Array = []
	for f in flags:
		fl.append([f.state, f.pos, (f.carrier as Participant).id if f.carrier else -1])
	s["flags"] = fl
	return s


func apply_net_state(s: Dictionary) -> void:
	super.apply_net_state(s)
	var fl: Array = s.get("flags", [])
	for i in mini(fl.size(), flags.size()):
		var f: Dictionary = flags[i]
		f.state = fl[i][0]
		f.pos = fl[i][1]
		f.carrier = m.get_participant(fl[i][2]) if int(fl[i][2]) >= 0 else null
		var node: Node3D = f.node
		node.global_position = f.pos + (Vector3(0, 1.2, 0.6) if f.state == "carried" else Vector3.ZERO)
		node.scale = Vector3.ONE * (0.6 if f.state == "carried" else 1.0)


func is_finished() -> bool:
	return team_scores[0] >= score_limit or team_scores[1] >= score_limit


func hud_text(_p: Participant) -> String:
	return "GREEN %d  ·  %d ORANGE   (captures to %d)" % [team_scores[0], team_scores[1], score_limit]


func status_text(p: Participant) -> String:
	if p.team < 0:
		return ""
	var own: Dictionary = flags[p.team]
	var enemy: Dictionary = flags[1 - p.team]
	if enemy.carrier == p:
		return "You have the flag! Bring it home!" if own.state == "home" else "You have the flag — but yours is gone!"
	if own.state == "carried":
		return "Your flag was taken!"
	if own.state == "dropped":
		return "Your flag is on the floor — touch it to return it"
	return ""


func winner_text() -> String:
	var t := leading_team()
	return "Draw!" if t < 0 else "%s wins!" % Teams.name_of(t)


func bot_objective(bot: Participant) -> Dictionary:
	if bot.team < 0:
		return {}
	var own: Dictionary = flags[bot.team]
	var enemy: Dictionary = flags[1 - bot.team]
	var pos: Vector3 = bot.pawn.global_position if bot.pawn and is_instance_valid(bot.pawn) else own.home
	var in_toy: bool = bot.pawn != null and is_instance_valid(bot.pawn) and bot.pawn.is_toy
	var role := bot.id % 3     # 0 = runner (on foot), 1 = defender, 2 = rider (uses toys)
	# carrying: run home (no fighting on the way: "carry" makes the bot sprint and only shoot what's ahead)
	if enemy.carrier == bot:
		return {"pos": own.home, "urgent": true, "carry": true}
	# we hold their flag but they hold ours: nobody can score until ours is back, so everyone goes for it
	var we_hold: bool = enemy.state == "carried" and enemy.carrier != null and (enemy.carrier as Participant).team == bot.team
	# our flag is lying on the floor: whoever is near goes to return it
	if own.state == "dropped" and (role == 1 or we_hold or pos.distance_to(own.pos) < 35.0):
		return {"pos": own.pos, "urgent": true, "eject_near": 4.0}
	# our flag was stolen: defenders and anyone close chase the thief
	if own.state == "carried" and own.carrier and own.carrier.pawn and is_instance_valid(own.carrier.pawn):
		var thief: Vector3 = (own.carrier.pawn as Pawn).global_position
		if role == 1 or we_hold or pos.distance_to(thief) < 40.0:
			return {"pos": thief, "urgent": true}
	if role == 1:
		# guard: a fixed post per bot (not a new random point every think), a little out from the flag
		var a := float(bot.id) * 2.39996
		return {"pos": own.home + Vector3(cos(a), 0, sin(a)) * 6.0}
	# a teammate has their flag: escort
	if we_hold and enemy.carrier.pawn and is_instance_valid(enemy.carrier.pawn):
		return {"pos": (enemy.carrier.pawn as Pawn).global_position + Vector3(float(bot.id % 5) - 2.0, 0, float(bot.id % 3) - 1.0) * 3.0}
	var target: Vector3 = enemy.pos if enemy.state == "dropped" else enemy.home
	# riders take a toy there, then hop out next to the flag
	if role == 2 and in_toy:
		return {"pos": target, "urgent": true, "eject_near": 7.0}
	# don't walk into their defence alone: wait at the edge of their base for a teammate (a few seconds at most)
	var d_flag := pos.distance_to(target)
	if enemy.state == "home" and not in_toy and d_flag < STAGE_FAR and d_flag > STAGE_NEAR:
		var since: float = _stage_since.get(bot.id, -1.0)
		if since < 0.0:
			since = m.elapsed
			_stage_since[bot.id] = since
		if m.elapsed - since < STAGE_WAIT and _buddies_near(bot, pos, 14.0) == 0:
			return {"pos": pos, "urgent": false, "stage": true}
	elif d_flag >= STAGE_FAR:
		_stage_since.erase(bot.id)
	if role == 2:
		return {"pos": target, "urgent": false, "eject_near": 7.0}
	return {"pos": target, "urgent": true, "eject_near": 7.0}


const STAGE_FAR := 42.0  ## attackers gather this far from the enemy flag...
const STAGE_NEAR := 24.0 ## ...until they are this close (then they commit)
const STAGE_WAIT := 6.0  ## seconds an attacker waits for a buddy before going alone
var _stage_since := {}


## Living teammates (not defenders guarding home) within r of pos.
func _buddies_near(bot: Participant, pos: Vector3, r: float) -> int:
	var n := 0
	for p in m.participants:
		if p == bot or p.team != bot.team or p.pawn == null or not is_instance_valid(p.pawn) or not p.pawn.alive:
			continue
		if p.pawn.global_position.distance_to(pos) < r:
			n += 1
	return n
