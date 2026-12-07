class_name ModeTakeover
extends GameMode
## Toy Takeover (original mode): every 2 seconds each team scores 1 point per toy it controls.
## Grab toys, keep them alive, wreck the ones the enemy is riding.

const TICK := 2.0

var _acc := 0.0


func _init() -> void:
	mode_name = "Toy Takeover"
	team_based = true


func setup(match_node: Match) -> void:
	super.setup(match_node)
	score_limit = int(m.config.get("score_limit", 60))
	if score_limit < 20:
		score_limit = 60


func controlled_counts() -> Array[int]:
	var c: Array[int] = [0, 0]
	for p in m.participants:
		if p.team >= 0 and p.pawn and is_instance_valid(p.pawn) and p.pawn.is_toy and p.pawn.alive:
			c[p.team] += 1
	return c


func tick(delta: float) -> void:
	_acc += delta
	if _acc < TICK:
		return
	_acc -= TICK
	var c := controlled_counts()
	for t in 2:
		team_scores[t] += c[t]
	for p in m.participants:
		if p.pawn and p.pawn.is_toy:
			p.score += 1


func on_kill(killer: Participant, victim: Participant) -> void:
	if killer and victim and killer != victim and killer.team != victim.team:
		killer.score += 1


func on_toy_destroyed(attacker: Participant, toy: Pawn) -> void:
	if attacker and toy.participant and toy.participant.team != attacker.team:
		attacker.score += 3


func is_finished() -> bool:
	return team_scores[0] >= score_limit or team_scores[1] >= score_limit


func hud_text(_p: Participant) -> String:
	var c := controlled_counts()
	return "GREEN %d (%d toys)  ·  (%d toys) %d ORANGE   (to %d)" % [team_scores[0], c[0], c[1], team_scores[1], score_limit]


func status_text(p: Participant) -> String:
	if p.pawn and p.pawn is Trooper:
		return "Grab a toy to score!"
	return ""


func winner_text() -> String:
	var t := leading_team()
	return "Draw!" if t < 0 else "%s wins!" % Teams.name_of(t)


func bot_objective(bot: Participant) -> Dictionary:
	# in a toy: hunt the enemy's toys; on foot: the toy logic in the bot already prefers free toys
	if bot.pawn and bot.pawn.is_toy:
		var best: Pawn = null
		var best_d := INF
		for n in m.get_tree().get_nodes_in_group("toys"):
			var t := n as Pawn
			if t.alive and t.participant and t.participant.team != bot.team:
				var d := t.global_position.distance_to(bot.pawn.global_position)
				if d < best_d:
					best_d = d
					best = t
		if best:
			return {"pos": best.global_position}
	return {}
