class_name ModeKOTH
extends GameMode
## King of the Toybox: hold the glowing zone. Every second the zone is held by only one side
## (team, or a single player in free-for-all) that side scores a point. Toys count too.

var hill_pos := Vector3.ZERO
var hill_radius := 10.0
var holder := -99            ## team id (team mode) or participant id (ffa); -99 = nobody, -1 = contested
var _acc := 0.0
var _zone: MeshInstance3D
var _zone_mat: StandardMaterial3D
var _crown: Node3D
var ffa := false


func _init() -> void:
	mode_name = "King of the Toybox"
	team_based = true


func setup(match_node: Match) -> void:
	ffa = str(match_node.config.get("teams", "on")) == "off"
	team_based = not ffa
	super.setup(match_node)
	score_limit = int(m.config.get("score_limit", 100))
	if score_limit < 30:
		score_limit = 100
	var hill: Dictionary = m.info.get("hill", {})
	hill_pos = hill.get("pos", Vector3.ZERO)
	hill_radius = hill.get("radius", 10.0)
	_zone_mat = Mats.fx(Color(1, 1, 1, 0.18))
	_zone = MeshGen.cylinder(hill_radius, 7.0, _zone_mat, hill_pos + Vector3(0, 3.5, 0), null, -1.0, 40)
	_zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.world_root.add_child(_zone)
	var ring := MeshGen.torus(hill_radius - 0.4, hill_radius, Mats.emissive(Color(1.0, 0.85, 0.3), 2.0), hill_pos + Vector3(0, 0.25, 0), null)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.world_root.add_child(ring)
	_crown = Node3D.new()
	m.world_root.add_child(_crown)
	_crown.global_position = hill_pos + Vector3(0, 12, 0)
	var gold := Mats.plastic(Color(1.0, 0.8, 0.2), 0.2)
	MeshGen.cylinder(2.0, 1.4, gold, Vector3.ZERO, _crown, 2.3, 20)
	for i in 5:
		var a := TAU * i / 5.0
		MeshGen.sphere(0.45, Mats.plastic(Color(0.95, 0.25, 0.4), 0.2), Vector3(cos(a) * 2.25, 1.2, sin(a) * 2.25), _crown, 10)


func _key(p: Participant) -> int:
	return p.id if ffa else p.team


func tick(delta: float) -> void:
	var present := {}
	for p in m.participants:
		var pawn := p.pawn
		if pawn == null or not is_instance_valid(pawn) or not pawn.alive:
			continue
		var d := Vector2(pawn.global_position.x - hill_pos.x, pawn.global_position.z - hill_pos.z).length()
		if d < hill_radius and absf(pawn.global_position.y - hill_pos.y) < 8.0:
			present[_key(p)] = true
	if present.size() == 1:
		holder = present.keys()[0]
	elif present.size() > 1:
		holder = -1
	else:
		holder = -99
	var c := Color(1, 1, 1, 0.15)
	if holder == -1:
		c = Color(1.0, 0.3, 0.3, 0.22 + 0.1 * sin(m.elapsed * 8.0))
	elif holder != -99:
		var col := Teams.color_of(holder) if not ffa else m.get_participant(holder).color
		c = Color(col, 0.28)
	_zone_mat.albedo_color = c
	_crown.rotation.y += delta * 1.2
	_crown.position.y = hill_pos.y + 12.0 + sin(m.elapsed * 2.0) * 0.6
	if holder >= 0:
		_acc += delta
		if _acc >= 1.0:
			_acc -= 1.0
			if ffa:
				m.get_participant(holder).score += 1
			else:
				team_scores[holder] += 1
				for p in m.participants:
					if p.team == holder and p.pawn and p.pawn.global_position.distance_to(hill_pos) < hill_radius + 1.0:
						p.score += 1
	else:
		_acc = 0.0


func net_state() -> Dictionary:
	var s := super.net_state()
	s["h"] = holder
	return s


func apply_net_state(s: Dictionary) -> void:
	super.apply_net_state(s)
	holder = int(s.get("h", -99))
	var c := Color(1, 1, 1, 0.15)
	if holder == -1:
		c = Color(1.0, 0.3, 0.3, 0.25)
	elif holder != -99:
		var op := m.get_participant(holder)
		c = Color(Teams.color_of(holder) if not ffa else (op.color if op else Color.WHITE), 0.28)
	_zone_mat.albedo_color = c


func on_kill(killer: Participant, victim: Participant) -> void:
	if killer and victim and killer != victim:
		killer.kills += 0
		killer.score += 2


func is_finished() -> bool:
	if ffa:
		for p in m.participants:
			if p.score >= score_limit:
				return true
		return false
	return team_scores[0] >= score_limit or team_scores[1] >= score_limit


func hud_text(p: Participant) -> String:
	if ffa:
		return "You %d / %d" % [p.score, score_limit]
	return "GREEN %d  ·  %d ORANGE   (to %d)" % [team_scores[0], team_scores[1], score_limit]


func status_text(p: Participant) -> String:
	if holder == -1:
		return "The Toybox is contested!"
	if holder == -99:
		return "Take the Toybox!"
	if holder == _key(p):
		return "You hold the Toybox!"
	return "The enemy holds the Toybox!"


func winner_text() -> String:
	if ffa:
		var best: Participant = null
		for o in m.participants:
			if best == null or o.score > best.score:
				best = o
		return "%s is King of the Toybox!" % best.name
	var t := leading_team()
	return "Draw!" if t < 0 else "%s wins!" % Teams.name_of(t)


func bot_objective(bot: Participant) -> Dictionary:
	var off := Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6)) * hill_radius
	return {"pos": hill_pos + off, "urgent": holder != _key(bot) and bot.id % 3 != 0}
